#!/bin/sh
set -eu
[ "$#" -ge 1 ] || { echo "Usage: $0 package.deb [ssh-host]" >&2; exit 2; }
package=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
host=${2:-ipad}
root=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
work=$(mktemp -d /tmp/omnikit-packaged-reexports.XXXXXX)
remote=$(ssh "$host" '/var/jb/usr/bin/mktemp -d /var/jb/tmp/omnikit-packaged-reexports.XXXXXX')
trap 'rm -rf "$work"; ssh "$host" "rm -rf $remote"' EXIT
(cd "$work" && tar -xOf "$package" data.tar.lzma | tar -xJf -)
libs="$work/var/jb/Library/OmniKit"
xcrun swiftc -target arm64-apple-ios15.0 -sdk "$sdk" "$root/tools/research/swift-darwin-reexports/client.swift" -o "$work/client-original"
ldid -S "$work/client-original"
for name in errno signal stdio; do
    library="$libs/libswift_$name.dylib"
    xcrun dyld_info -linked_dylibs "$library" | grep -q '/usr/lib/swift/libswiftDarwin.dylib'
    xcrun otool -D "$library" | grep -qx "/usr/lib/swift/libswift_$name.dylib"
    cp "$work/client-original" "$work/client-$name"
    xcrun install_name_tool -change /usr/lib/swift/libswiftDarwin.dylib "/usr/lib/swift/libswift_$name.dylib" "$work/client-$name"
    ldid -S "$work/client-$name"
done
scp -O "$libs"/*.dylib "$work"/client-* "$host:$remote/" >/dev/null
ssh "$host" "chmod 755 $remote"
ssh "$host" "PROBE_DIR=$remote /var/jb/bin/sh -s" <<'REMOTE'
set -eu
expected='PASS: Darwin errno, POSIXErrorCode, SIG_IGN and stderr; Foundation URLComponents'
result=$(/var/jb/usr/bin/su mobile -c "$PROBE_DIR/client-original")
[ "$result" = "$expected" ] || { echo "FAIL: original: $result"; exit 1; }
for name in errno signal stdio; do
    result=$(/var/jb/usr/bin/su mobile -c "DYLD_INSERT_LIBRARIES=$PROBE_DIR/libswift_$name.dylib $PROBE_DIR/client-$name")
    [ "$result" = "$expected" ] || { echo "FAIL: $name: $result"; exit 1; }
    echo "PASS: packaged $name re-export"
done
REMOTE
