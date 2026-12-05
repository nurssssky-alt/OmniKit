#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=${OUT:-/tmp/omnikit-swift-reexports}
remote=/var/jb/tmp/omnikit-swift-reexports
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
make -C "$here" OUT="$out"
xcrun swiftc -target arm64-apple-ios15.0 -sdk "$sdk" "$here/client.swift" -o "$out/client-original"
ldid -S "$out/client-original"
for lib in errno signal stdio; do
    cp "$out/client-original" "$out/client-$lib"
    xcrun install_name_tool -change /usr/lib/swift/libswiftDarwin.dylib "/usr/lib/swift/libswift_$lib.dylib" "$out/client-$lib"
    xcrun dyld_info -imports "$out/client-$lib" | grep -q "from libswift_$lib"
    ldid -S "$out/client-$lib"
done
ssh "$host" "mkdir -p $remote"
scp -O "$out"/libswift_errno.dylib "$out"/libswift_signal.dylib "$out"/libswift_stdio.dylib "$out"/client-original "$out"/client-errno "$out"/client-signal "$out"/client-stdio "$host:$remote/"
ssh "$host" "PROBE_DIR=$remote /var/jb/bin/sh -s" <<'REMOTE'
set -eu
expected='PASS: Darwin errno, POSIXErrorCode, SIG_IGN and stderr; Foundation URLComponents'
for name in original errno signal stdio; do
    result=$(/var/jb/usr/bin/su mobile -c "DYLD_LIBRARY_PATH=$PROBE_DIR $PROBE_DIR/client-$name")
    [ "$result" = "$expected" ] || { echo "FAIL: $name: $result"; exit 1; }
    echo "PASS: $name: $result"
done
REMOTE
