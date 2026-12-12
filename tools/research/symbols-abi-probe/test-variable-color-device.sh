#!/bin/sh
# Compares value semantics with the host framework and an owned device fixture.
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -- "$here/../../.." && pwd)
host=${1:-ipad}
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
work=$(mktemp -d /tmp/omnikit-variable-color.XXXXXX)
remote=$(ssh "$host" '/var/jb/usr/bin/mktemp -d /var/jb/tmp/omnikit-variable-color.XXXXXX')
trap 'rm -rf "$work"; ssh "$host" "rm -rf $remote"' EXIT
xcrun swiftc "$here/variable-color-contract.swift" -o "$work/native"
"$work/native"
xcrun swiftc -target arm64-apple-ios15.0 -sdk "$sdk" -module-name Symbols \
    -emit-library -emit-module -emit-module-path "$work/Symbols.swiftmodule" -enable-library-evolution \
    -Xlinker -install_name -Xlinker /System/Library/Frameworks/Symbols.framework/Symbols \
    "$root/Tweaks/Compatibility/Symbols/Symbols.swift" -o "$work/libSymbols.dylib"
xcrun swiftc -target arm64-apple-ios15.0 -sdk "$sdk" -I "$work" -L "$work" -lSymbols \
    "$here/variable-color-contract.swift" -o "$work/client"
ldid -S "$work/libSymbols.dylib"
ldid -S "$work/client"
ssh "$host" "chmod 755 $remote"
scp -O "$work/client" "$work/libSymbols.dylib" "$host:$remote/" >/dev/null
baseline=$(ssh "$host" "/var/jb/usr/bin/su mobile -c '$remote/client'" 2>&1) || true
case "$baseline" in
    *'Library not loaded: /System/Library/Frameworks/Symbols.framework/Symbols'*) echo 'PASS: missing Symbols control' ;;
    *) echo "FAIL: unexpected control: $baseline"; exit 1 ;;
esac
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'DYLD_INSERT_LIBRARIES=$remote/libSymbols.dylib $remote/client'" 2>&1)
[ "$result" = 'PASS: variable color value semantics' ] || { echo "FAIL: device fixture: $result"; exit 1; }
echo 'PASS: native and fixture variable color value semantics agree'
