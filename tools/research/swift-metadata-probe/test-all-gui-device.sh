#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -- "$here/../../.." && pwd)
out=/tmp/omnikit-swift-redirection
static=/tmp/omnikit-static-combined
remote=/var/jb/tmp/omnikit-combined-gui
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
old=${OLD_SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
"$here/../static-array-probe/test-combined-bridge-device.sh" "$host"
"$here/prepare-synchronization-gui-device.sh" "$host"
xcrun swiftc -O -target arm64-apple-ios18.0 -sdk "$sdk" -parse-as-library -c "$here/gui-static-arrays.swift" -o "$out/gui-static.o"
xcrun clang -target arm64-apple-ios16.0 -isysroot "$sdk" -fobjc-arc "$here/all-adapters-gui.m" "$out/gui-metadata.o" "$out/gui-observation.o" "$out/gui-synchronization.o" "$out/gui-static.o" /tmp/omnikit-symbol-probe/insert-image/Symbols -framework UIKit -framework Foundation -L/tmp/omnikit-gui-reexports -lswift_errno -L"$sdk/usr/lib/swift" -lswiftCore -lswiftObservation -lswiftSynchronization -lswiftFoundation -o "$out/client-system"
python3 "$here/redirect-client-fixture.py" "$out/client-system"
python3 "$here/../static-array-probe/redirect-combined-fixture.py" "$out/client-system"
ldid -S "$out/client-system"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$old" -DOMNIKIT_TEST_CELL_FALLBACK -dynamiclib "$here/adapter.c" "$here/cell-metadata.c" "$here/safe-relative.c" -L"$old/usr/lib/swift" -lswiftCore -Wl,-install_name,@rpath/libOmniKitMetadataProbe.dylib -o "$out/libOmniKitMetadataProbe.dylib"
ldid -S "$out/libOmniKitMetadataProbe.dylib"
scp -O "$out/client-system" "$host:$remote/OmniKitGUIProbe.app/OmniKitGUIProbe"
scp -O "$out/libOmniKitMetadataProbe.dylib" "$static/libOmniKitStaticBridge.dylib" "$static/libOmniKitBridge.dylib" "$host:$remote/"
"$root/tools/vesper/.venv/bin/python" "$here/test-synchronization-gui-device.py" --host "$host" --static-arrays
