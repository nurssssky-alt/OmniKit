#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-static-metadata-test
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
mkdir -p "$out"
xcrun clang -target arm64-apple-ios15.0 -isysroot /Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk -c "$here/../swift-metadata-probe/adapter.c" -o "$out/adapter.o"
ssh "$host" 'mkdir -p /var/jb/tmp/omnikit-static-metadata-test'
for mode in string integer; do
    flag=''
    [ "$mode" = string ] || flag='-DINTEGER'
    xcrun swiftc -O $flag -target arm64-apple-ios18.0 -sdk "$sdk" -emit-ir "$here/concrete-metadata-experiment.swift" -o "$out/$mode.ll"
    python3 - "$out/$mode.ll" "$out/$mode-alias.ll" <<'PYCODE'
import pathlib, sys
source = pathlib.Path(sys.argv[1]).read_text()
old = '$ss20__StaticArrayStorageCN'
if old not in source:
    raise SystemExit('fixture did not emit static array metadata')
pathlib.Path(sys.argv[2]).write_text(source.replace(old, '$ss19__EmptyArrayStorageCN'))
PYCODE
    xcrun clang -target arm64-apple-ios18.0 -isysroot "$sdk" -c "$out/$mode-alias.ll" -o "$out/$mode.o"
    xcrun swiftc -target arm64-apple-ios18.0 -sdk "$sdk" "$out/$mode.o" "$out/adapter.o" -o "$out/$mode"
    ldid -S "$out/$mode"
    scp -O "$out/$mode" "$host:/var/jb/tmp/omnikit-static-metadata-test/"
    result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c /var/jb/tmp/omnikit-static-metadata-test/$mode" 2>&1)
    [ "$result" = 'PASS: concrete storage metadata bridge' ] || { printf 'FAIL %s: %s\n' "$mode" "$result" >&2; exit 1; }
done
echo 'PASS: fixture bridges String and Int arrays using type-specific metadata'
