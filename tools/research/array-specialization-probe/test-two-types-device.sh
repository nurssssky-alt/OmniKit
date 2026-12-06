#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-two-types
remote=/var/jb/tmp/omnikit-two-types
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
old=${OLD_SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
mkdir -p "$out"
xcrun swiftc -O -target arm64-apple-ios18.0 -sdk "$sdk" -emit-ir "$here/two-types.swift" -o "$out/original.ll"
python3 - "$out/original.ll" "$out/client.ll" <<'PY'
import pathlib, sys
s = pathlib.Path(sys.argv[1]).read_text()
old = '$ss12_ArrayBufferV19_getElementSlowPathyyXlSiFyXl_Ts5'
if old not in s:
    raise SystemExit('missing expected fixture import')
pathlib.Path(sys.argv[2]).write_text(s.replace(old, 'omnikit_array_slow_path'))
PY
xcrun clang -target arm64-apple-ios18.0 -isysroot "$sdk" -c "$out/client.ll" -o "$out/client.o"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$old" -c "$here/two-types-wrapper.c" -o "$out/slow.o"
xcrun swiftc -O -parse-as-library -target arm64-apple-ios15.0 -sdk "$old" -c "$here/slow-path-metadata.swift" -o "$out/metadata.o"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$old" -c "$here/../swift-metadata-probe/adapter.c" -o "$out/swift-adapter.o"
xcrun swiftc -target arm64-apple-ios18.0 -sdk "$sdk" "$out/client.o" "$out/slow.o" "$out/metadata.o" "$out/swift-adapter.o" -o "$out/client"
ldid -S "$out/client"
ssh "$host" "mkdir -p $remote"
scp -O "$out/client" "$host:$remote/"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c $remote/client" 2>&1)
case "$result" in *'first observed'*'same buffer'*'PASS: both element types'*|*'PASS: both element types'*'first observed'*'same buffer'*) ;; *) printf 'FAIL: %s\n' "$result" >&2; exit 1 ;; esac
echo 'PASS: different typed accesses reached wrapper with identical buffer'
