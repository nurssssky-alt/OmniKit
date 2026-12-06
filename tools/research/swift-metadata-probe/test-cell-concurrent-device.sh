#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-cell-concurrent
remote=/var/jb/tmp/omnikit-cell-concurrent
old=${OLD_SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
mkdir -p "$out"
"$here/../synchronization-probe/test-load-device.sh" "$host"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$old" -DOMNIKIT_TEST_CELL_FALLBACK -c "$here/adapter.c" -o "$out/adapter.o"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$old" -c "$here/cell-metadata.c" -o "$out/cell.o"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$old" -c "$here/safe-relative.c" -o "$out/safe-relative.o"
xcrun swiftc -target arm64-apple-ios18.0 -sdk "$sdk" "$here/../synchronization-probe/ConcurrentClient.swift" "$out/adapter.o" "$out/cell.o" "$out/safe-relative.o" -o "$out/client"
ldid -S "$out/client"
ssh "$host" "mkdir -p $remote"
scp -O "$out/client" "$host:$remote/"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'DYLD_LIBRARY_PATH=/var/jb/tmp/omnikit-sync-probe $remote/client'" 2>&1)
[ "$result" = 'PASS: mutex concurrent counter 80000' ] || { printf 'FAIL: %s\n' "$result" >&2; exit 1; }
echo 'PASS: concurrent mutex fixture with research metadata adapter'
