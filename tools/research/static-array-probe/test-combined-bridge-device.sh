#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-static-combined
remote=/var/jb/tmp/omnikit-static-combined
old=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
mkdir -p "$out"
"$here/test-device.sh" "$host"
xcrun swiftc -O -parse-as-library -target arm64-apple-ios15.0 -sdk "$old" -emit-library -Xlinker -install_name -Xlinker @rpath/libOmniKitBridge.dylib "$here/materializing-bridge.swift" -o "$out/libOmniKitBridge.dylib"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$old" -dynamiclib "$here/reexport-marker.c" -Wl,-install_name,@rpath/libOmniKitStaticBridge.dylib -Wl,-reexport_library,"$old/usr/lib/swift/libswiftCore.tbd" -Wl,-reexport_library,"$out/libOmniKitBridge.dylib" -Xlinker -alias -Xlinker '_$ss19__EmptyArrayStorageCN' -Xlinker '_$ss20__StaticArrayStorageCN' -Xlinker -alias -Xlinker _omnikit_bridge -Xlinker '_$sSa10FoundationE19_bridgeToObjectiveCSo7NSArrayCyF' -o "$out/libOmniKitStaticBridge.dylib"
python3 "$here/patch-reexport-fixture.py"
xcrun dyld_info -exports "$out/libOmniKitStaticBridge.dylib" | grep -q '_$ss20__StaticArrayStorageCN.*from libswiftCore'
xcrun dyld_info -exports "$out/libOmniKitStaticBridge.dylib" | grep -q '_$sSa10FoundationE19_bridgeToObjectiveCSo7NSArrayCyF.*from libOmniKitBridge'
cp /tmp/omnikit-static-array-probe/client "$out/client"
python3 "$here/redirect-combined-fixture.py" "$out/client"
xcrun dyld_info -imports "$out/client" | grep -q '_$ss20__StaticArrayStorageCN  (from libOmniKitStaticBridge)'
ldid -S "$out/libOmniKitBridge.dylib"
ldid -S "$out/libOmniKitStaticBridge.dylib"
ldid -S "$out/client"
ssh "$host" "mkdir -p $remote"
scp -O "$out/client" "$out/libOmniKitStaticBridge.dylib" "$out/libOmniKitBridge.dylib" "$host:$remote/"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'DYLD_INSERT_LIBRARIES=$remote/libOmniKitStaticBridge.dylib DYLD_LIBRARY_PATH=$remote $remote/client'" 2>&1)
[ "$result" = 'PASS: static array and Foundation bridge' ] || { printf 'FAIL: %s\n' "$result" >&2; exit 1; }
echo 'PASS: redirected fixture static array and materialized bridge'
