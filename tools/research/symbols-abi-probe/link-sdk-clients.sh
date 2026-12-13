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
metadata="$libs/libOmniKitSwiftMetadata.dylib"
metadata_exports="$here/../../../Tweaks/Compatibility/SwiftCore/Metadata/exports.txt"
sed 's/2$//' "$metadata_exports" > "$work/native-lookups"
llvm-nm -m -u "$metadata" > "$work/metadata.bindings"
awk '/\(undefined\) external .* \(from libswiftCore\)/ {print $3}' \
    "$work/metadata.bindings" | sort > "$work/metadata-imports"
diff -u "$work/native-lookups" "$work/metadata-imports"

check_platform() {
    local minimum=${2:-18.0}
    llvm-objdump --macho --arch=arm64 --private-headers "$1" > "$work/platform"
    if ! grep -Eq '^ +platform ios$' "$work/platform" ||
       ! awk -v target="$minimum" '$1=="minos" && $2==target {found=1} END {exit !found}' "$work/platform" ||
       ! grep -Eq '^ +sdk 18\.5$' "$work/platform"; then
        echo "Expected arm64 iOS $minimum built with SDK 18.5: $1" >&2
        exit 1
    fi
}

link_client() {
    local name=$1 minimum=$2
    shift 2
    local object="$clients/${name%.local}.o"
    local markers=()
    check_platform "$object" "$minimum"
    llvm-nm -uj "$object" | sort -u > "$work/imports"
    diff -u "${object%.o}.imports" "$work/imports"
    # Optional autolink markers from newer SDK overlays may remain weak.
    # Require the linker to resolve all actual calls and metadata.
    llvm-nm -m -u "$object" > "$work/$name.undefined"
    while read -r marker; do
        markers+=(-U "$marker")
    done < <(awk '/\(undefined\) weak external __swift_FORCE_LOAD_/{print $4}' "$work/$name.undefined")
    # Keep available runtime functions in the system library. Only the absent
    # metadata entry points should need the separately packaged dependency.
    ld64.lld -arch arm64 -platform_version ios "$minimum" 18.5 -syslibroot "$sdk" \
        -L"$sdk/usr/lib/swift" -ignore_auto_link "$@" -lswiftCore "$metadata" -lswiftDarwin -lSystem -lobjc \
        -framework Foundation -lswiftFoundation -rpath @executable_path "${markers[@]}" \
        "$object" -o "$work/$name"
    ldid -S "$work/$name"
    check_platform "$work/$name" "$minimum"
    llvm-nm -m -u "$work/$name" > "$work/$name.bindings"
    grep -Fxq '_swift_getTypeByMangledNameInContext2' "$work/imports"
    comm -12 "$metadata_exports" "$work/imports" > "$work/required-metadata"
    awk '/\(undefined\) external .* \(from libOmniKitSwiftMetadata\)/ {print $3}' \
        "$work/$name.bindings" | sort > "$work/client-metadata"
    diff -u "$work/required-metadata" "$work/client-metadata"
    llvm-nm -jU "$work/$name" | sort -u > "$work/defined"
    if grep -Fxf "$metadata_exports" "$work/defined"; then
        echo "$name contains a test-only runtime definition" >&2
        exit 1
    fi
    awk '/\(dynamically looked up\)/ && !/weak external __swift_FORCE_LOAD_/ {
        print "Unexpected dynamic lookup:", $0
        failed = 1
    } END { exit failed }' "$work/$name.bindings"
    awk '/^_\$s7Symbols/ {print}' "$work/imports" > "$work/symbol-refs"
    awk '/\(undefined\) external .* \(from Symbols\)/ {print $3}' "$work/$name.bindings" \
        | sort -u > "$work/symbol-bindings"
    diff -u "$work/symbol-refs" "$work/symbol-bindings"
}

link_client effects 18.0 "$symbols"
# Link the same SDK object against a private copy of the owned adapter.
# Preserve the absolute dependency in the control and the package itself.
local_symbols="$work/Symbols"
cp "$symbols" "$local_symbols"
install_name_tool -id @rpath/local/Symbols.framework/Symbols "$local_symbols"
ldid -S "$local_symbols"
link_client effects.local 18.0 "$local_symbols"
diff -u "$work/effects.bindings" "$work/effects.local.bindings"
check_symbols_load() {
    llvm-objdump --macho --private-headers "$1" | awk '
        $1 == "cmd" { cmd = $2 }
        $1 == "name" && /Symbols.framework\/Symbols/ { print cmd, $2 }
    ' > "$work/load"
    echo "LC_LOAD_DYLIB $2" | diff -u - "$work/load"
}
check_symbols_load "$work/effects" /System/Library/Frameworks/Symbols.framework/Symbols
check_symbols_load "$work/effects.local" @rpath/local/Symbols.framework/Symbols
link_client transition 18.0 "$symbols" "$ui" -framework SwiftUI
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

binaries=("$work/effects" "$work/effects.local" "$work/transition" "$ui" "$metadata")
if (( ${#options[@]} )); then
    storage="$libs/libOmniKitStaticArrays.dylib"
    # Compare Apple's original binaries with clients linked from the same objects.
    for version in 16 17 18; do
        name=arrays$version
        if [[ $version == 18 ]]; then name=arrays; fi
        check_platform "$clients/$name.system" "$version.0"
        llvm-nm -m -u "$clients/$name.system" > "$work/system-bindings"
        lookup=_swift_getTypeByMangledNameInContext2
        if [[ $version == 16 ]]; then lookup=_swift_getTypeByMangledNameInContext; fi
        grep -Fq "external $lookup (from libswiftCore)" "$work/system-bindings"
        if [[ $version == 18 ]]; then
            grep -Fq 'external _$ss20__StaticArrayStorageCN (from libswiftCore)' "$work/system-bindings"
        fi
        cp "$clients/$name.system" "$work/$name.system"
        ldid -S "$work/$name.system"
        binaries+=("$work/$name.system")
    done
    link_client arrays17 17.0 -lswiftDispatch -lswiftObjectiveC -lswiftCoreFoundation
    binaries+=("$work/arrays17")
    clang -Wall -Wextra -Werror -target arm64-apple-ios16.0 -isysroot "$sdk" \
        -c "$here/../static-array-probe/storage-layout.c" -o "$work/layout.o"
    # Both processes load both libraries. Only their link order differs.
    link_layout control-layout -framework Foundation "$storage"
    link_layout storage-layout "$storage"
    binaries+=("$storage" "$work/control-layout" "$work/storage-layout")
    for client in arrays stress; do
        link_client "$client" 18.0 "$storage" -lswiftDispatch -lswiftObjectiveC -lswiftCoreFoundation
    done
    link_client combined 18.0 "$storage" "$symbols" "$ui" -framework SwiftUI
    for method in 34_conditionallyBridgeFromObjectiveC 36_unconditionallyBridgeFromObjectiveC; do
        grep -Eq "FoundationE${method}.*\\(from Foundation\\)" "$work/stress.bindings"
    done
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
mkdir -p "$destination/local/Symbols.framework"
cp "$local_symbols" "$destination/local/Symbols.framework/Symbols"
cp "${binaries[@]}" "$destination/"
bash "$here/../swift-metadata-probe/link-packaged.sh" "$metadata" "$destination"
(
    cd "$destination"
    clients_to_hash=(effects transition)
    if [[ -f combined ]]; then clients_to_hash+=(combined); fi
    sha256sum "${clients_to_hash[@]}" > clients.sha256
)
echo 'PASS: arm64 SDK clients linked with the expected providers'
