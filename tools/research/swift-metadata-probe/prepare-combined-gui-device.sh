#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-swift-redirection
symbol=/tmp/omnikit-symbol-probe
reexports=/tmp/omnikit-gui-reexports
remote=/var/jb/tmp/omnikit-combined-gui
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
make -C "$here" OUT="$out" all
make -C "$here/../early-dyld-probe/symbol" OUT="$symbol" insert-image
make -C "$here/../swift-darwin-reexports" OUT="$reexports"
xcrun clang -target arm64-apple-ios16.0 -isysroot "$sdk" -Dmain=metadata_probe_main -c "$here/client.c" -o "$out/gui-metadata.o"
xcrun clang -target arm64-apple-ios16.0 -isysroot "$sdk" -fobjc-arc "$here/combined-gui.m" "$out/gui-metadata.o" "$symbol/insert-image/Symbols" -framework UIKit -framework Foundation -L"$reexports" -lswift_errno -L"$sdk/usr/lib/swift" -lswiftCore -o "$out/client-system"
python3 "$here/redirect-client-fixture.py" "$out/client-system"
ldid -S "$out/client-system"
ssh "$host" "mkdir -p $remote/OmniKitGUIProbe.app"
scp -O "$out/client-system" "$host:$remote/OmniKitGUIProbe.app/OmniKitGUIProbe"
scp -O "$here/../early-dyld-probe/Info.plist" "$host:$remote/OmniKitGUIProbe.app/Info.plist"
scp -O "$out/libOmniKitMetadataProbe.dylib" "$symbol/insert-image/Symbols" "$reexports/libswift_errno.dylib" "$host:$remote/"
echo 'Prepared owned combined GUI fixture'
