#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-static-array-operations
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
mkdir -p "$out"
xcrun clang -target arm64-apple-ios15.0 -isysroot /Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk -c "$here/../swift-metadata-probe/adapter.c" -o "$out/adapter.o"
xcrun swiftc -O -target arm64-apple-ios18.0 -sdk "$sdk" -emit-ir "$here/operations.swift" -o "$out/client.ll"
python3 - "$out/client.ll" "$out/alias.ll" <<'PY'
import pathlib, sys
source = pathlib.Path(sys.argv[1]).read_text()
old = '$ss20__StaticArrayStorageCN'
if old not in source:
    raise SystemExit('fixture did not emit static array metadata')
pathlib.Path(sys.argv[2]).write_text(source.replace(old, '$ss19__EmptyArrayStorageCN'))
PY
xcrun clang -target arm64-apple-ios18.0 -isysroot "$sdk" -c "$out/alias.ll" -o "$out/alias.o"
xcrun swiftc -target arm64-apple-ios18.0 -sdk "$sdk" "$out/alias.o" "$out/adapter.o" -o "$out/alias"
ldid -S "$out/alias"
ssh "$host" 'mkdir -p /var/jb/tmp/omnikit-static-array-operations'
scp -O "$out/alias" "$host:/var/jb/tmp/omnikit-static-array-operations/"
result=$(ssh "$host" '/var/jb/usr/bin/su mobile -c /var/jb/tmp/omnikit-static-array-operations/alias' 2>&1)
[ "$result" = 'PASS: static array copy, mutation and filtering' ] || { printf 'FAIL: %s\n' "$result" >&2; exit 1; }
echo 'PASS: tested Swift operations work with the unsafe metadata alias'
