#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=${OUT:-/tmp/omnikit-static-array-probe}
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
mkdir -p "$out"
xcrun swiftc -O -target arm64-apple-ios18.0 -sdk "$sdk" -emit-ir "$here/client.swift" -o "$out/client.ll"
grep -q '__StaticArrayStorageCN.*_swiftImmortalRefCount' "$out/client.ll"
xcrun clang -target arm64-apple-ios15.0 -isysroot /Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk -c "$here/../swift-metadata-probe/adapter.c" -o "$out/adapter.o"
xcrun swiftc -O -target arm64-apple-ios18.0 -sdk "$sdk" "$here/client.swift" "$out/adapter.o" -o "$out/client"
xcrun llvm-objdump --macho --bind "$out/client" | grep -q 'libswiftCore.*__StaticArrayStorageCN'
ldid -S "$out/client"
ssh "$host" 'mkdir -p /var/jb/tmp/omnikit-static-array-probe'
scp -O "$out/client" "$host:/var/jb/tmp/omnikit-static-array-probe/"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c /var/jb/tmp/omnikit-static-array-probe/client" 2>&1)
case "$result" in
 'PASS: static array and Foundation bridge') echo 'baseline: passed' ;;
 *'Symbol not found: _$ss20__StaticArrayStorageCN'*) echo 'baseline: missing static-array metadata' ;;
 *) printf 'Unexpected result: %s\n' "$result" >&2; exit 1 ;;
esac
xcrun swiftc -O -Xfrontend -disable-readonly-static-objects -target arm64-apple-ios18.0 -sdk "$sdk" "$here/client.swift" "$out/adapter.o" -o "$out/client-no-static"
if xcrun llvm-objdump --macho --bind "$out/client-no-static" | grep -q '__StaticArrayStorageCN'; then
    echo 'FAIL: static-array metadata remains imported' >&2
    exit 1
fi
ldid -S "$out/client-no-static"
scp -O "$out/client-no-static" "$host:/var/jb/tmp/omnikit-static-array-probe/"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c /var/jb/tmp/omnikit-static-array-probe/client-no-static" 2>&1)
[ "$result" = 'PASS: static array and Foundation bridge' ] || { printf 'FAIL: %s\n' "$result" >&2; exit 1; }
echo 'no-static: array and Foundation bridge passed'
