#!/usr/bin/env bash
# Link the project's own SDK objects on Linux. Only temporary files run as mobile.
set -euo pipefail
export LC_ALL=C
if [ "$#" -ne 2 ]; then
    echo "Usage: $0 package.deb sdk-clients-directory" >&2
    exit 2
fi
here=$(cd "$(dirname "$0")" && pwd)
sdk=${SDK:-${THEOS:?Set THEOS or SDK}/sdks/iPhoneOS16.5.sdk}
clients=$2
work=$(mktemp -d)
remote=
ssh_options=(-o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=8)
tablet() { ssh -T "${ssh_options[@]}" ipad "$@"; }
mobile() { tablet "/var/jb/usr/bin/su mobile -c 'cd $remote && $1'"; }
cleanup() {
    rm -r "$work"
    if [[ $remote =~ ^/var/jb/tmp/omnikit-abi\.[a-zA-Z0-9]{8}$ ]]; then
        tablet "rm -r '$remote'"
    fi
}
trap cleanup EXIT

sh "$here/test-package.sh" "$1" "$clients"
dpkg-deb -x "$1" "$work/package"
libs="$work/package/var/jb/Library/OmniKit"
symbols="$libs/libOmniKitSymbols.dylib"
ui="$libs/libOmniKitSwiftUI.dylib"
clang -target arm64-apple-ios16.0 -isysroot "$sdk" -c "$here/../swift-metadata-probe/adapter.c" -o "$work/metadata.o"

link_client() {
    local name=$1
    shift
    local object="$clients/$name.o"
    local markers=()
    # Optional autolink markers from newer SDK overlays may remain weak.
    # Require the linker to resolve all actual calls and metadata.
    llvm-nm -m -u "$object" > "$work/$name.undefined"
    while read -r marker; do
        markers+=(-U "$marker")
    done < <(awk '/\(undefined\) weak external __swift_FORCE_LOAD_/{print $4}' "$work/$name.undefined")
    ld64.lld -arch arm64 -platform_version ios 18.0 18.5 -syslibroot "$sdk" \
        -L"$sdk/usr/lib/swift" -ignore_auto_link -lswiftCore -lswiftDarwin -lSystem -lobjc \
        -framework Foundation -lswiftFoundation -rpath @executable_path "${markers[@]}" \
        "$object" "$work/metadata.o" "$@" -o "$work/$name"
    ldid -S "$work/$name"
    llvm-nm -m -u "$work/$name" > "$work/$name.bindings"
}

link_client effects "$symbols"
link_client transition "$symbols" "$ui" -framework SwiftUI
awk '/^_\$s7Symbols/ { print }' "$here/expected-symbols.txt" "$here/claude.txt" "$here/claude-widget.txt" \
    | sort -u > "$work/required"
awk '/\(undefined\) external .* \(from Symbols\)/ {print $3}' "$work/effects.bindings" | sort -u > "$work/bound"
comm -23 "$work/required" "$work/bound" > "$work/missing"
if [ -s "$work/missing" ]; then
    echo 'Required Symbols imports missing from the linked client' >&2
    cat "$work/missing" >&2
    exit 1
fi
grep -q 'ContentTransitionV12symbolEffect_.*(from libOmniKitSwiftUI)' "$work/transition.bindings"
grep -q 'ContentTransitionV8identity.*(from SwiftUI)' "$work/transition.bindings"
grep -q 'ContentTransitionV7opacity.*(from SwiftUI)' "$work/transition.bindings"

[[ $(tablet 'uname -m') = iPad6,4 ]] || { echo 'Expected the test iPad' >&2; exit 1; }
remote=$(tablet 'mktemp -d /var/jb/tmp/omnikit-abi.XXXXXXXX')
[[ $remote =~ ^/var/jb/tmp/omnikit-abi\.[a-zA-Z0-9]{8}$ ]] || exit 1
tablet "chmod 755 $remote && mkdir $remote/Symbols.framework"
scp -O -q "${ssh_options[@]}" "$work/effects" "$work/transition" "$ui" "ipad:$remote/"
scp -O -q "${ssh_options[@]}" "$symbols" "ipad:$remote/Symbols.framework/Symbols"
[ "$(mobile 'id -u')" = 501 ]
# The device's su can return zero when its child aborts in dyld.
mobile ./effects > "$work/control" 2>&1 || true
if ! grep -Fq 'Library not loaded: /System/Library/Frameworks/Symbols.framework/Symbols' "$work/control" ||
   grep -Fq 'entered effects client' "$work/control"; then
    echo 'Unexpected result for the absent framework control' >&2
    cat "$work/control" >&2
    exit 1
fi
echo 'PASS: missing Symbols stops the control before main'
mobile "DYLD_FRAMEWORK_PATH=$remote ./effects" > "$work/observed"
diff -u "$clients/native.txt" "$work/observed"
grep -Fxq 'PASS: effects client' "$work/observed"
echo 'PASS: packaged Symbols matches the native reference'
mobile "DYLD_FRAMEWORK_PATH=$remote ./transition" | tee "$work/transitions"
grep -Fxq 'PASS: native SwiftUI identity and opacity for automatic, replace and magic' "$work/transitions"
