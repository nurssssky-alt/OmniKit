#!/bin/sh
# Build and test the actual experimental module in owned CLI processes only.
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -- "$here/../../.." && pwd)
host=${1:-ipad}
package=${2:-}
theos=${THEOS:-/Users/nurssssky/theos}
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
client_sdk=$(xcrun --sdk iphoneos --show-sdk-path)
work=$(mktemp -d /tmp/omnikit-observation-module.XXXXXX)
remote=$(ssh "$host" '/var/jb/usr/bin/mktemp -d /var/jb/tmp/omnikit-observation-module.XXXXXX')
trap 'rm -rf "$work"; ssh "$host" "rm -rf $remote"' EXIT
THEOS="$theos" make -C "$root/Tweaks/Compatibility/Observation" \
    THEOS_PACKAGE_SCHEME=rootless ARCHS=arm64 TARGET=iphone:clang:16.5:15.0 all >"$work/build.log" 2>&1
library="$root/Tweaks/Compatibility/Observation/.theos/obj/debug/libswiftObservation.dylib"
if [ -n "$package" ]; then
    package=$(cd "$(dirname "$package")" && pwd)/$(basename "$package")
    (cd "$work" && tar -xOf "$package" data.tar.lzma | tar -xJf -)
    library="$work/var/jb/Library/OmniKit/libswiftObservation.dylib"
fi
xcrun otool -D "$library" | grep -qx '/usr/lib/swift/libswiftObservation.dylib'
nm -gU "$library" | awk '{print $NF}' | sort > "$work/exports.txt"
missing=$(comm -23 "$here/expected-symbols.txt" "$work/exports.txt")
[ -z "$missing" ] || { printf 'Missing symbols:\n%s\n' "$missing"; exit 1; }
xcrun swiftc -target arm64-apple-ios17.0 -sdk "$client_sdk" -swift-version 5 \
    "$here/sdk-client.swift" -o "$work/sdk-client"
cp "$root/Tweaks/Compatibility/Observation/.theos/obj/debug/arm64/libswiftObservation.swiftmodule" "$work/Observation.swiftmodule"
cp "$library" "$work/libswiftObservation.dylib"
xcrun swiftc -target arm64-apple-ios15.0 -sdk "$sdk" -swift-version 5 -I "$work" -L "$work" \
    -l swiftObservation "$here/test.swift" -o "$work/test"
ldid -S "$work/sdk-client"
ldid -S "$work/test"
ssh "$host" "chmod 755 $remote"
scp -O "$library" "$work/sdk-client" "$work/test" "$host:$remote/" >/dev/null
baseline=$(ssh "$host" "/var/jb/usr/bin/su mobile -c '$remote/sdk-client'" 2>&1) || true
case "$baseline" in
    *'Library not loaded: /usr/lib/swift/libswiftObservation.dylib'*) echo 'PASS: missing-library control' ;;
    *) echo "FAIL: unexpected control result: $baseline"; exit 1 ;;
esac
basic=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'DYLD_INSERT_LIBRARIES=$remote/libswiftObservation.dylib $remote/sdk-client'")
[ "$basic" = 'observation sdk client passed' ] || { echo "FAIL: basic behavior: $basic"; exit 1; }
expanded=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'DYLD_INSERT_LIBRARIES=$remote/libswiftObservation.dylib $remote/test'")
[ "$expanded" = 'PASS: properties, timing, nested, throw, TLS and concurrent registration' ] || { echo "FAIL: expanded behavior: $expanded"; exit 1; }
echo 'PASS: new SDK basic client and older-runtime behavioral client exercised the experimental Observation module'
