#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=${OUT:-/tmp/omnikit-static-array-probe}
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
mkdir -p "$out"
xcrun clang -target arm64-apple-ios15.0 -isysroot /Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk -c "$here/../swift-metadata-probe/adapter.c" -o "$out/adapter.o"
xcrun swiftc -O -target arm64-apple-ios18.0 -sdk "$sdk" "$here/client.swift" "$out/adapter.o" -o "$out/client"
xcrun llvm-objdump --macho --bind "$out/client" | grep -q 'libswiftCore.*__StaticArrayStorageCN'
ldid -S "$out/client"
ssh "$host" 'mkdir -p /var/jb/tmp/omnikit-static-array-probe'
scp -O "$out/client" "$host:/var/jb/tmp/omnikit-static-array-probe/"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c /var/jb/tmp/omnikit-static-array-probe/client" 2>&1)
case "$result" in
 'PASS: static array and Foundation bridge') printf '%s\n' "$result" ;;
 *'Symbol not found: _$ss20__StaticArrayStorageCN'*) echo 'BLOCKED: missing static-array metadata'; exit 1 ;;
 *) printf 'Unexpected result: %s\n' "$result" >&2; exit 1 ;;
esac
