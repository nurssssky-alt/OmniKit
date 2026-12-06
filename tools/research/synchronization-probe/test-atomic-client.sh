#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=${OUT:-/tmp/omnikit-sync-client}
remote=/var/jb/tmp/omnikit-sync-client
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
mkdir -p "$out"
xcrun clang -target arm64-apple-ios15.0 -isysroot /Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk -c "$here/../swift-metadata-probe/adapter.c" -o "$out/adapter.o"
xcrun swiftc -target arm64-apple-ios18.0 -sdk "$sdk" "$here/AtomicClient.swift" "$out/adapter.o" -o "$out/client"
ldid -S "$out/client"
"$here/test-load-device.sh"
ssh "$host" "mkdir -p $remote"
scp -O "$out/client" "$host:$remote/"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'DYLD_LIBRARY_PATH=/var/jb/tmp/omnikit-sync-probe $remote/client'" 2>&1)
case "$result" in
  'PASS: atomic concurrent increments and compare-exchange') printf '%s\n' "$result" ;;
  *'Symbol not found: _$s15Synchronization19_Atomic64BitStorageVN'*) printf '%s\n' 'BLOCKED: missing atomic storage metadata'; exit 1 ;;
  *'Symbol not found: _swift_getTypeByMangledNameInContext2'*) printf '%s\n' 'BLOCKED: missing libswiftCore metadata symbol'; exit 1 ;;
  *) printf 'Unexpected result: %s\n' "$result" >&2; exit 1 ;;
esac
