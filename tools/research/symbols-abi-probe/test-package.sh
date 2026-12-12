#!/bin/sh
set -eu
[ "$#" -eq 1 ] || { echo "Usage: $0 package.deb" >&2; exit 2; }

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
export LC_ALL=C
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
adapter=var/jb/Library/OmniKit/libOmniKitSymbols.dylib
install_name=/System/Library/Frameworks/Symbols.framework/Symbols

dpkg-deb --fsys-tarfile "$1" > "$work/data.tar"
if ! tar -xOf "$work/data.tar" "$adapter" > "$work/adapter.dylib" 2>/dev/null &&
   ! tar -xOf "$work/data.tar" "./$adapter" > "$work/adapter.dylib" 2>/dev/null; then
    printf 'Missing %s in %s\n' "$adapter" "$1" >&2
    exit 1
fi

objdump() {
    if [ "$(uname -s)" = Darwin ]; then
        xcrun llvm-objdump "$@"
    else
        llvm-objdump "$@"
    fi
}

objdump --macho --arch=arm64 --dylib-id "$work/adapter.dylib" > "$work/id"
if [ "$(sed -n '2p' "$work/id")" != "$install_name" ]; then
    printf 'Expected arm64 dylib with install name %s\n' "$install_name" >&2
    cat "$work/id" >&2
    exit 1
fi

objdump --macho --arch=arm64 --exports-trie "$work/adapter.dylib" > "$work/trie"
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
exit "$failed"
