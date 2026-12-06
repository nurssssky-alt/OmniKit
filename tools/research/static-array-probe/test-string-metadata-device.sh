#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-static-metadata-test
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
mkdir -p "$out"
xcrun swiftc -O -target arm64-apple-ios18.0 -sdk "$sdk" -emit-ir "$here/string-metadata-experiment.swift" -o "$out/client.ll"
python3 - "$out/client.ll" "$out/alias.ll" <<'PY'
import pathlib, sys
source = pathlib.Path(sys.argv[1]).read_text()
old = '$ss20__StaticArrayStorageCN'
if old not in source:
    raise SystemExit('fixture did not emit static array metadata')
pathlib.Path(sys.argv[2]).write_text(source.replace(old, '$ss19__EmptyArrayStorageCN'))
PY
xcrun clang -target arm64-apple-ios18.0 -isysroot "$sdk" -c "$out/alias.ll" -o "$out/alias.o"
xcrun clang -target arm64-apple-ios15.0 -isysroot /Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk -c "$here/../swift-metadata-probe/adapter.c" -o "$out/adapter.o"
xcrun swiftc -target arm64-apple-ios18.0 -sdk "$sdk" "$out/alias.o" "$out/adapter.o" -o "$out/client"
ldid -S "$out/client"
ssh "$host" 'mkdir -p /var/jb/tmp/omnikit-static-metadata-test'
scp -O "$out/client" "$host:/var/jb/tmp/omnikit-static-metadata-test/"
result=$(ssh "$host" '/var/jb/usr/bin/su mobile -c /var/jb/tmp/omnikit-static-metadata-test/client' 2>&1)
[ "$result" = 'PASS: string storage metadata bridge' ] || { printf 'FAIL: %s\n' "$result" >&2; exit 1; }
echo 'PASS: fixture bridge with substituted String-specific metadata'
