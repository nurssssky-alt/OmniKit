#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=${OUT:-/tmp/omnikit-static-array-probe}
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
mkdir -p "$out"
xcrun clang -target arm64-apple-ios15.0 -isysroot /Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk -c "$here/../swift-metadata-probe/adapter.c" -o "$out/adapter.o"
xcrun swiftc -O -target arm64-apple-ios18.0 -sdk "$sdk" -emit-ir "$here/client.swift" -o "$out/client.ll"
python3 - "$out/client.ll" "$out/alias.ll" <<'PY'
import sys
from pathlib import Path
source = Path(sys.argv[1]).read_text()
old = '$ss20__StaticArrayStorageCN'
new = '$ss19__EmptyArrayStorageCN'
if source.count(old) != 2:
    raise SystemExit('unexpected static metadata references')
Path(sys.argv[2]).write_text(source.replace(old, new))
PY
xcrun clang -target arm64-apple-ios18.0 -isysroot "$sdk" -c "$out/alias.ll" -o "$out/alias.o"
xcrun swiftc -target arm64-apple-ios18.0 -sdk "$sdk" "$out/alias.o" "$out/adapter.o" -o "$out/alias"
ldid -S "$out/alias"
ssh "$host" 'mkdir -p /var/jb/tmp/omnikit-static-array-probe'
scp -O "$out/alias" "$host:/var/jb/tmp/omnikit-static-array-probe/"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c /var/jb/tmp/omnikit-static-array-probe/alias" 2>&1)
case "$result" in
 *'Fatal error: Array index out of range'*) echo 'PASS: empty-array metadata produces the expected bridge failure' ;;
 *) printf 'Unexpected result: %s\n' "$result" >&2; exit 1 ;;
esac
xcrun swiftc -O -D READ_ONLY -target arm64-apple-ios18.0 -sdk "$sdk" -emit-ir "$here/client.swift" -o "$out/read.ll"
python3 - "$out/read.ll" "$out/read-alias.ll" <<'PY'
import sys
from pathlib import Path
source = Path(sys.argv[1]).read_text()
old = '$ss20__StaticArrayStorageCN'
if source.count(old) != 2:
    raise SystemExit('unexpected static metadata references')
Path(sys.argv[2]).write_text(source.replace(old, '$ss19__EmptyArrayStorageCN'))
PY
xcrun clang -target arm64-apple-ios18.0 -isysroot "$sdk" -c "$out/read-alias.ll" -o "$out/read-alias.o"
xcrun swiftc -target arm64-apple-ios18.0 -sdk "$sdk" "$out/read-alias.o" "$out/adapter.o" -o "$out/read-alias"
ldid -S "$out/read-alias"
scp -O "$out/read-alias" "$host:/var/jb/tmp/omnikit-static-array-probe/"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c /var/jb/tmp/omnikit-static-array-probe/read-alias" 2>&1)
[ "$result" = 'PASS: direct array read' ] || { printf 'FAIL: %s\n' "$result" >&2; exit 1; }
echo 'PASS: direct read succeeds despite bridge failure'
