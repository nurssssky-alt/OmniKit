#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-static-combined
remote=/var/jb/tmp/omnikit-static-combined
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
old=${OLD_SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
"$here/test-combined-bridge-device.sh" "$host"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$old" -c "$here/../swift-metadata-probe/adapter.c" -o "$out/metadata.o"
xcrun swiftc -O -target arm64-apple-ios18.0 -sdk "$sdk" "$here/materializing-cases.swift" "$out/metadata.o" -o "$out/client"
python3 "$here/redirect-combined-fixture.py" "$out/client"
xcrun dyld_info -imports "$out/client" | grep -q '_$ss20__StaticArrayStorageCN  (from libOmniKitStaticBridge)'
xcrun dyld_info -imports "$out/client" | grep -q '_$sSa10FoundationE19_bridgeToObjectiveCSo7NSArrayCyF  (from libOmniKitStaticBridge)'
ldid -S "$out/client"
scp -O "$out/client" "$host:$remote/client-cases"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'DYLD_INSERT_LIBRARIES=$remote/libOmniKitStaticBridge.dylib DYLD_LIBRARY_PATH=$remote $remote/client-cases'" 2>&1)
[ "$result" = 'PASS: String Int object empty and copy-on-write bridge cases' ] || { printf 'FAIL: %s\n' "$result" >&2; exit 1; }
echo 'PASS: redirected static arrays and bridge fixture cases'
