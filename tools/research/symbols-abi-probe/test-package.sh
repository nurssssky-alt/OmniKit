#!/bin/sh
set -eu
arrays=0
if [ "${1:-}" = --static-arrays ]; then
    arrays=1
    shift
fi
[ "$#" -ge 1 ] && [ "$#" -le 2 ] || { echo "Usage: $0 [--static-arrays] package.deb [sdk-clients-directory]" >&2; exit 2; }

here=$(CDPATH='' cd -- "$(dirname "$0")" && pwd)
export LC_ALL=C
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
libdir=var/jb/Library/OmniKit
install_name=/System/Library/Frameworks/Symbols.framework/Symbols

dpkg-deb --fsys-tarfile "$1" > "$work/data.tar"
extract_library() {
    if ! tar -xOf "$work/data.tar" "$libdir/$1" > "$work/$1" 2>/dev/null &&
       ! tar -xOf "$work/data.tar" "./$libdir/$1" > "$work/$1" 2>/dev/null; then
        printf 'Missing %s/%s in package\n' "$libdir" "$1" >&2
        exit 1
    fi
}

objdump() {
    if [ "$(uname -s)" = Darwin ]; then
        xcrun llvm-objdump "$@"
    else
        llvm-objdump "$@"
    fi
}

extract_library libOmniKitSymbols.dylib
objdump --macho --arch=arm64 --dylib-id "$work/libOmniKitSymbols.dylib" > "$work/id"
if [ "$(sed -n '2p' "$work/id")" != "$install_name" ]; then
    printf 'Expected arm64 dylib with install name %s\n' "$install_name" >&2
    cat "$work/id" >&2
    exit 1
fi

objdump --macho --arch=arm64 --exports-trie "$work/libOmniKitSymbols.dylib" > "$work/trie"
awk '$2 ~ /^_\$s7Symbols/ { print $2 }' "$work/trie" | sort -u > "$work/exports"

failed=0
for client in sora claude claude-widget; do
    case "$client" in
        sora) manifest="$here/expected-symbols.txt" ;;
        *) manifest="$here/$client.txt" ;;
    esac
    awk '!/^#/ && NF { print }' "$manifest" | sort -u > "$work/imports"
    if [ ! -s "$work/imports" ]; then
        printf 'Empty import list for %s\n' "$client" >&2
        exit 1
    fi
    comm -23 "$work/imports" "$work/exports" > "$work/missing"
    if [ -s "$work/missing" ]; then
        printf '%s is missing required exports:\n' "$client" >&2
        cat "$work/missing" >&2
        failed=1
    else
        printf '%s: all %s required exports present\n' "$client" "$(awk 'END { print NR }' "$work/imports")"
    fi
done
if [ "$#" -eq 2 ]; then
    extract_library libOmniKitSwiftMetadata.dylib
    metadata="$work/libOmniKitSwiftMetadata.dylib"
    objdump --macho --arch=arm64 --dylib-id "$metadata" > "$work/metadata-id"
    grep -Fxq '@rpath/libOmniKitSwiftMetadata.dylib' "$work/metadata-id"
    objdump --macho --arch=arm64 --exports-trie "$metadata" > "$work/metadata-trie"
    awk '/^0x/ {print $2}' "$work/metadata-trie" | sort > "$work/metadata-exports"
    diff -u "$here/../../../Tweaks/Compatibility/SwiftCore/Metadata/exports.txt" "$work/metadata-exports"
    objdump --macho --arch=arm64 --dylibs-used "$metadata" > "$work/metadata-deps"
    grep -Eq '^[[:space:]]+/usr/lib/swift/libswiftCore\.dylib ' "$work/metadata-deps"
    echo 'PASS: separate metadata library exports five lookups and depends on system Core'

    extract_library libOmniKitSwiftUI.dylib
    objdump --macho --arch=arm64 --dylib-id "$work/libOmniKitSwiftUI.dylib" > "$work/ui-id"
    grep -Fxq '@rpath/libOmniKitSwiftUI.dylib' "$work/ui-id"
    objdump --macho --arch=arm64 --exports-trie "$work/libOmniKitSwiftUI.dylib" > "$work/ui-trie"
    awk '/^_\$s7Symbols/ {print}' "$2/effects.imports" "$2/transition.imports" > "$work/sdk"
    if [ "$arrays" = 1 ]; then
        awk '/^_\$s7Symbols/ {print}' "$2/combined.imports" >> "$work/sdk"
    fi
    sort -u "$work/sdk" > "$work/sdk-symbols"
    test -s "$work/sdk-symbols"
    comm -23 "$work/sdk-symbols" "$work/exports" > "$work/missing"
    if [ -s "$work/missing" ]; then
        echo 'Missing Symbols exports for the iOS 18 SDK clients' >&2
        cat "$work/missing" >&2
        failed=1
    fi
    grep -F '_$s7SwiftUI17ContentTransitionV12symbolEffect_' "$2/transition.imports" > "$work/transition"
    awk '$2 ~ /^_\$s7SwiftUI/ {print $2}' "$work/ui-trie" > "$work/ui-exports"
    diff -u "$work/transition" "$work/ui-exports"
    echo 'PASS: SwiftUI adapter exports the SDK transition entry point'
fi
if [ "$arrays" = 1 ]; then
    extract_library libOmniKitStaticArrays.dylib
    storage="$work/libOmniKitStaticArrays.dylib"
    objdump --macho --arch=arm64 --dylib-id "$storage" > "$work/storage-id"
    grep -Fxq '@rpath/libOmniKitStaticArrays.dylib' "$work/storage-id"
    objdump --macho --arch=arm64 --exports-trie "$storage" > "$work/storage-trie"
    awk '/^0x/ { print $2 }' "$work/storage-trie" | sort > "$work/storage-exports"
    diff -u "$here/../../../Tweaks/Compatibility/SwiftCore/exports.txt" "$work/storage-exports"
    if [ "$#" -eq 2 ]; then
        for client in arrays stress combined; do
            comm -23 "$work/storage-exports" "$2/$client.imports" > "$work/missing"
            if [ -s "$work/missing" ]; then
                echo "Missing expected imports from $client" >&2
                cat "$work/missing" >&2
                exit 1
            fi
        done
    fi
    echo 'PASS: static array library exports only the metadata and the Array bridge'
fi
exit "$failed"
