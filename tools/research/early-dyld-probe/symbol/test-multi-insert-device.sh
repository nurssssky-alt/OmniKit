#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=${OUT:-/tmp/omnikit-multi-insert}
remote=/var/jb/tmp/omnikit-multi-insert
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
make -C "$here" OUT=/tmp/omnikit-symbol-probe insert-image
make -C "$here/../../swift-darwin-reexports" OUT="$out"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" "$here/multi-main.c" /tmp/omnikit-symbol-probe/insert-image/Symbols -L"$out" -lswift_errno -o "$out/client-multi"
ldid -S "$out/client-multi"
xcrun dyld_info -linked_dylibs "$out/client-multi" | grep -q '/System/Library/Frameworks/Symbols.framework/Symbols'
xcrun dyld_info -linked_dylibs "$out/client-multi" | grep -q '/usr/lib/swift/libswift_errno.dylib'
ssh "$host" "mkdir -p $remote"
scp -O "$out/client-multi" /tmp/omnikit-symbol-probe/insert-image/Symbols "$out/libswift_errno.dylib" "$host:$remote/"
ssh "$host" "PROBE_DIR=$remote /var/jb/bin/sh -s" <<'REMOTE'
set -u
if baseline=$("$PROBE_DIR/client-multi" 2>&1); then
    echo "FAIL: missing dependencies unexpectedly launched: $baseline"
    exit 1
fi
case "$baseline" in
    *'Symbols.framework/Symbols'*) ;;
    *) echo "FAIL: unexpected baseline: $baseline"; exit 1 ;;
esac
result=$(DYLD_INSERT_LIBRARIES="$PROBE_DIR/Symbols:$PROBE_DIR/libswift_errno.dylib" "$PROBE_DIR/client-multi" 2>&1)
[ "$result" = 'PASS: Symbols marker and Swift errno imports both resolved' ] || { echo "FAIL: combined insertion: $result"; exit 1; }
echo 'PASS: two directly inserted images resolved two absent required install names in the same process'
REMOTE
