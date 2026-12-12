#!/usr/bin/env bash
# Link the project's own SDK objects on Linux. No device access.
set -euo pipefail
export LC_ALL=C
options=()
if [[ ${1:-} == --static-arrays ]]; then
    options+=(--static-arrays)
    shift
fi
if [ "$#" -ne 3 ]; then
    echo "Usage: $0 [--static-arrays] package.deb sdk-clients-directory new-output-directory" >&2
    exit 2
fi
here=$(cd "$(dirname "$0")" && pwd)
sdk=${SDK:-${THEOS:?Set THEOS or SDK}/sdks/iPhoneOS16.5.sdk}
clients=$2
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
destination=$3

sh "$here/test-package.sh" "${options[@]}" "$1" "$clients"
dpkg-deb -x "$1" "$work/package"
libs="$work/package/var/jb/Library/OmniKit"
symbols="$libs/libOmniKitSymbols.dylib"
ui="$libs/libOmniKitSwiftUI.dylib"
clang -target arm64-apple-ios16.0 -isysroot "$sdk" -c "$here/../swift-metadata-probe/adapter.c" -o "$work/metadata.o"

check_platform() {
    llvm-objdump --macho --arch=arm64 --private-headers "$1" > "$work/platform"
    if ! grep -Eq '^ +platform ios$' "$work/platform" ||
       ! grep -Eq '^ +minos 18\.0$' "$work/platform" ||
       ! grep -Eq '^ +sdk 18\.5$' "$work/platform"; then
        echo "Expected arm64 iOS 18.0 built with SDK 18.5: $1" >&2
        exit 1
    fi
}

link_client() {
    local name=$1
    shift
    local object="$clients/$name.o"
    local markers=()
    check_platform "$object"
    llvm-nm -uj "$object" | sort -u > "$work/imports"
    diff -u "$clients/$name.imports" "$work/imports"
    # Optional autolink markers from newer SDK overlays may remain weak.
    # Require the linker to resolve all actual calls and metadata.
    llvm-nm -m -u "$object" > "$work/$name.undefined"
    while read -r marker; do
        markers+=(-U "$marker")
    done < <(awk '/\(undefined\) weak external __swift_FORCE_LOAD_/{print $4}' "$work/$name.undefined")
    ld64.lld -arch arm64 -platform_version ios 18.0 18.5 -syslibroot "$sdk" \
        -L"$sdk/usr/lib/swift" -ignore_auto_link "$@" -lswiftCore -lswiftDarwin -lSystem -lobjc \
        -framework Foundation -lswiftFoundation -rpath @executable_path "${markers[@]}" \
        "$object" "$work/metadata.o" -o "$work/$name"
    ldid -S "$work/$name"
    check_platform "$work/$name"
    llvm-nm -m -u "$work/$name" > "$work/$name.bindings"
    awk '/\(dynamically looked up\)/ && !/weak external __swift_FORCE_LOAD_/ {
        print "Unexpected dynamic lookup:", $0
        failed = 1
    } END { exit failed }' "$work/$name.bindings"
    awk '/^_\$s7Symbols/ {print}' "$work/imports" > "$work/symbol-refs"
    awk '/\(undefined\) external .* \(from Symbols\)/ {print $3}' "$work/$name.bindings" \
        | sort -u > "$work/symbol-bindings"
    diff -u "$work/symbol-refs" "$work/symbol-bindings"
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

link_layout() {
    local name=$1
    shift
    ld64.lld -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
        -L"$sdk/usr/lib/swift" -ignore_auto_link "$@" -lswiftCore -lSystem -lobjc \
        -framework Foundation -rpath @executable_path "$work/layout.o" -o "$work/$name"
    ldid -S "$work/$name"
}

binaries=("$work/effects" "$work/transition" "$ui")
if (( ${#options[@]} )); then
    storage="$libs/libOmniKitStaticArrays.dylib"
    clang -Wall -Wextra -Werror -target arm64-apple-ios16.0 -isysroot "$sdk" \
        -c "$here/../static-array-probe/storage-layout.c" -o "$work/layout.o"
    # Both processes load both libraries. Only their link order differs.
    link_layout control-layout -framework Foundation "$storage"
    link_layout storage-layout "$storage"
    binaries+=("$storage" "$work/control-layout" "$work/storage-layout")
    for client in arrays stress; do
        link_client "$client" "$storage" -lswiftDispatch -lswiftObjectiveC -lswiftCoreFoundation
    done
    link_client combined "$storage" "$symbols" "$ui" -framework SwiftUI
    grep -q 'ContentTransitionV12symbolEffect_.*(from libOmniKitSwiftUI)' "$work/combined.bindings"
    for client in arrays stress combined; do
        llvm-objdump --macho --reloc "$clients/$client.o" > "$work/relocations"
        awk '/^Relocation information/ {constants = /\(__DATA,__const\)/}
             constants && /_\$ss20__StaticArrayStorageCN/ {found = 1}
             END {exit !found}' "$work/relocations" || {
            echo "$client is missing a compiler-emitted static array" >&2
            exit 1
        }
        awk '/\(undefined\) external .* \(from libOmniKitStaticArrays\)/ {print $3}' \
            "$work/$client.bindings" | sort -u > "$work/array-bindings"
        diff -u "$here/../../../Tweaks/Compatibility/SwiftCore/exports.txt" "$work/array-bindings"
        binaries+=("$work/$client")
    done
fi

mkdir -- "$destination"
mkdir "$destination/Symbols.framework"
cp "$symbols" "$destination/Symbols.framework/Symbols"
cp "${binaries[@]}" "$destination/"
echo 'PASS: arm64 SDK clients linked with the expected providers'
