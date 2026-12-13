#!/usr/bin/env bash
# Build the direct OmniKit app: one UIKit runner, linked to the provided
# @rpath/OmniKit.dylib. Nothing is bundled and nothing is spawned.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
lib=${1:?expected OmniKit.dylib}
app=${2:?expected output .app}
sdk=${SDK:-${THEOS:?set THEOS or SDK}/sdks/iPhoneOS16.5.sdk}

lib=$(cd "$(dirname "$lib")" && pwd)/$(basename "$lib")
app=$(cd "$(dirname "$app")" && pwd)/$(basename "$app")

for tool in clang magick ldid llvm-nm llvm-objdump; do
    command -v "$tool" >/dev/null || { echo "FAIL · missing $tool" >&2; exit 1; }
done
for file in "$lib" "$here/main.m" "$here/Info.plist"; do
    [[ -f "$file" ]] || { echo "FAIL · missing $file" >&2; exit 1; }
done
[[ ! -e "$app" ]] || { echo "FAIL · output exists: $app" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -r "$work"' EXIT

# The provided library must be the arm64 @rpath/OmniKit.dylib and must export
# exactly the two entry points the runner imports.
llvm-objdump --macho --private-headers "$lib" > "$work/lib.headers"
grep -Fq 'name @rpath/OmniKit.dylib' "$work/lib.headers" ||
    { echo "FAIL · install name is not @rpath/OmniKit.dylib" >&2; exit 1; }
llvm-nm -j --defined-only "$lib" > "$work/lib.exports"
for symbol in _OmniKitDirectCheck _OmniKitIsEnabled; do
    grep -Fxq "$symbol" "$work/lib.exports" ||
        { echo "FAIL · $lib does not define $symbol" >&2; exit 1; }
done

extra=()
if [[ $# == 4 ]]; then
    dpkg-deb -x "$3" "$work/package"
    root="$work/package/var/jb/Library/OmniKit"
    extra+=(-DOD_SDK_CLIENTS -Wl,-ignore_auto_link)
    for name in arrays stress; do
        obj="$4/$name.o"
        llvm-objdump --macho --private-headers "$obj" > "$work/platform"
        grep -Eq 'minos +18\.0$' "$work/platform"
        grep -Eq 'sdk +18\.5$' "$work/platform"
        llvm-objcopy --redefine-sym "_main=_OD$name" "$obj" "$work/$name.o"
        llvm-nm -gUj "$work/$name.o" > "$work/exports"
        grep -Fxq "_OD$name" "$work/exports"
        grep -Fq "_\$s6${name}" "$work/exports" ||
            { echo "FAIL · wrong Swift module for $name" >&2; exit 1; }
        llvm-objdump --macho --reloc "$obj" > "$work/relocs"
        grep -Fq '_$ss20__StaticArrayStorageCN' "$work/relocs"
        extra+=("$work/$name.o")
        llvm-nm -m -u "$obj" >> "$work/imports"
    done
    while read -r weak; do
        extra+=(-Xlinker -U -Xlinker "$weak")
    done < <(awk '/weak external __swift_FORCE_LOAD_/ {print $4}' "$work/imports" | sort -u)
    extra+=("$root/libOmniKitStaticArrays.dylib" "$root/libOmniKitSwiftMetadata.dylib"
        -L"$sdk/usr/lib/swift" -lswiftCore -lswiftDarwin -lswiftFoundation
        -lswiftDispatch -lswiftObjectiveC -lswiftCoreFoundation)
elif [[ $# != 2 ]]; then
    echo "Usage: $0 OmniKit.dylib output.app [package.deb sdk-clients]" >&2
    exit 1
fi

mkdir "$app"
cp "$here/Info.plist" "$app/"
magick -size 152x152 xc:'#142140' -fill none -stroke '#73e8cd' -strokewidth 11 \
    -draw 'circle 76,76 76,25' -stroke white -strokewidth 8 \
    -draw 'polyline 52,76 69,93 103,59' -alpha off PNG24:"$app/Icon.png"

clang -target arm64-apple-ios16.0 -isysroot "$sdk" -fobjc-arc -fuse-ld=lld \
    -I"$here/../../../../Tweaks/Compatibility/OmniKitC/include" \
    "${extra[@]}" -framework UIKit -framework Foundation -framework CoreGraphics \
    -Wl,-rpath,/var/jb/Library/OmniKit/Direct \
    "$here/main.m" "$lib" -o "$app/OmniDirect"
ldid -S "$app/OmniDirect"

# Only the runner, its plist and its icon; no copied libraries.
bundled=$(find "$app" -mindepth 1 -maxdepth 1 \( -name '*.dylib' -o -name '*.framework' \) -print -quit)
[[ -z "$bundled" ]] || { echo "FAIL · bundled libraries are not allowed: $bundled" >&2; exit 1; }
llvm-objdump --macho --dylibs-used "$app/OmniDirect" > "$work/used"
grep -Fq '@rpath/OmniKit.dylib' "$work/used" ||
    { echo "FAIL · runner does not link @rpath/OmniKit.dylib" >&2; exit 1; }
llvm-objdump --macho --private-headers "$app/OmniDirect" > "$work/headers"
grep -Fq '/var/jb/Library/OmniKit/Direct' "$work/headers" ||
    { echo "FAIL · missing /var/jb/Library/OmniKit/Direct rpath" >&2; exit 1; }

# Both checks must stay imports bound to OmniKit, and no process spawning.
llvm-nm -m -u "$app/OmniDirect" > "$work/bindings"
for symbol in _OmniKitDirectCheck _OmniKitIsEnabled; do
    grep -Eq "^[[:space:]]*\(undefined\) external ${symbol} \(from .*OmniKit" "$work/bindings" ||
        { echo "FAIL · $symbol is not imported from OmniKit" >&2; exit 1; }
done
if awk '$1=="(undefined)" && $2=="external" &&
        $3 ~ /^_(posix_spawn|posix_spawnp|fork|vfork|execve|execv|execl|execlp|execvp|system|popen)$/ {
            print; found=1
        } END { exit !found }' "$work/bindings"; then
    echo 'FAIL · runner must not spawn processes' >&2
    exit 1
fi

if [[ $# == 4 ]]; then
    grep -Fq 'external _swift_getTypeByMangledNameInContext2 (from libOmniKitSwiftMetadata)' "$work/bindings"
    while read -r symbol; do
        grep -Fq "external $symbol (from libOmniKitStaticArrays)" "$work/bindings"
    done < "$here/../../../../Tweaks/Compatibility/SwiftCore/exports.txt"
    for method in 34_conditionallyBridgeFromObjectiveC 36_unconditionallyBridgeFromObjectiveC; do
        grep -Eq "FoundationE${method}.*\\(from Foundation\\)" "$work/bindings"
    done
fi
echo 'PASS · OmniDirect linked @rpath/OmniKit.dylib'
