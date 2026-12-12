#!/bin/sh
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -- "$here/../../.." && pwd)
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
export LC_ALL=C
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
build="$work/libOmniKitSymbols.dylib"
install_name=/System/Library/Frameworks/Symbols.framework/Symbols

xcrun swiftc -target arm64-apple-ios15.0 -sdk "$sdk" \
    -module-name Symbols -emit-library -enable-library-evolution -swift-version 5 \
    -Xlinker -install_name -Xlinker "$install_name" \
    "$root/Tweaks/Compatibility/Symbols/Symbols.swift" -o "$build"
xcrun otool -D "$build" > "$work/install-name"
actual_install_name=$(sed -n '2p' "$work/install-name")
if [ "$actual_install_name" != "$install_name" ]; then
    printf 'Unexpected install name: %s\n' "$actual_install_name" >&2
    exit 1
fi

xcrun nm -gjU "$build" > "$work/nm"
sort -u "$work/nm" > "$work/exports"
sort -u "$here/expected-symbols.txt" > "$work/expected"
missing=$(comm -23 "$work/expected" "$work/exports")
if [ -n "$missing" ]; then
    printf 'Missing symbol names:\n%s\n' "$missing"
    exit 1
fi
echo 'PASS: install name matches and all expected Symbols names are exported'
