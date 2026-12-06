#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -- "$here/../../.." && pwd)
out=/tmp/omnikit-cell-fallback
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
remote=/var/jb/tmp/omnikit-combined-gui
mkdir -p "$out"
"$here/prepare-synchronization-gui-device.sh" "$host"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" -DOMNIKIT_TEST_CELL_FALLBACK -dynamiclib "$here/adapter.c" "$here/cell-metadata.c" "$here/safe-relative.c" -L"$sdk/usr/lib/swift" -lswiftCore -Wl,-install_name,@rpath/libOmniKitMetadataProbe.dylib -o "$out/libOmniKitMetadataProbe.dylib"
ldid -S "$out/libOmniKitMetadataProbe.dylib"
scp -O "$out/libOmniKitMetadataProbe.dylib" "$host:$remote/"
"$root/tools/vesper/.venv/bin/python" "$here/test-synchronization-gui-device.py" --host "$host"
