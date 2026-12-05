#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=${OUT:-/tmp/omnikit-swift-reexports}
remote=/var/jb/tmp/omnikit-swift-reexports-insert
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
make -C "$here" OUT="$out"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" "$here/client-errno.c" -L"$out" -lswift_errno -o "$out/client-errno-system-id"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" -dynamiclib "$here/carrier.c" -L"$out" -lswift_errno -Wl,-rpath,@loader_path -o "$out/carrier.dylib"
xcrun install_name_tool -change /usr/lib/swift/libswift_errno.dylib @loader_path/libswift_errno.dylib "$out/carrier.dylib"
ldid -S "$out/client-errno-system-id"
ldid -S "$out/carrier.dylib"
xcrun dyld_info -linked_dylibs "$out/client-errno-system-id" | grep -q '/usr/lib/swift/libswift_errno.dylib'
xcrun dyld_info -linked_dylibs "$out/carrier.dylib" | grep -q '@loader_path/libswift_errno.dylib'
ssh "$host" "mkdir -p $remote"
scp -O "$out/client-errno-system-id" "$out/carrier.dylib" "$out/libswift_errno.dylib" "$host:$remote/"
ssh "$host" "PROBE_DIR=$remote /var/jb/bin/sh -s" <<'REMOTE'
set -u
if baseline=$("$PROBE_DIR/client-errno-system-id" 2>&1); then
    echo "FAIL: missing Swift dylib unexpectedly launched: $baseline"
    exit 1
fi
case "$baseline" in
    *'libswift_errno.dylib'*) ;;
    *) echo "FAIL: unexpected baseline: $baseline"; exit 1 ;;
esac
result=$(DYLD_INSERT_LIBRARIES="$PROBE_DIR/libswift_errno.dylib" "$PROBE_DIR/client-errno-system-id" 2>&1)
[ "$result" = 'PASS: Swift errno getter called through the re-export' ] || { echo "FAIL: re-export launch: $result"; exit 1; }
if result=$(DYLD_INSERT_LIBRARIES="$PROBE_DIR/carrier.dylib" "$PROBE_DIR/client-errno-system-id" 2>&1); then
    echo "FAIL: carrier unexpectedly satisfied the main executable's direct dependency: $result"
    exit 1
fi
case "$result" in
    *'Library not loaded: /usr/lib/swift/libswift_errno.dylib'*) ;;
    *) echo "FAIL: unexpected carrier result: $result"; exit 1 ;;
esac
echo 'PASS: a directly inserted re-export satisfies the missing dependency; a nested adapter dependency does not'
REMOTE
