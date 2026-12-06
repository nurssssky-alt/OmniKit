#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-swift-redirection
remote=/var/jb/tmp/omnikit-combined-gui
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
"$here/prepare-synchronization-gui-device.sh" "$host"
xcrun clang -target arm64-apple-ios16.0 -isysroot "$sdk" "$here/synchronization-cli.c" "$out/gui-metadata.o" "$out/gui-observation.o" "$out/gui-synchronization.o" /tmp/omnikit-symbol-probe/insert-image/Symbols -framework Foundation -L/tmp/omnikit-gui-reexports -lswift_errno -L"$sdk/usr/lib/swift" -lswiftCore -lswiftObservation -lswiftSynchronization -lswiftFoundation -o "$out/client-system"
python3 "$here/redirect-client-fixture.py" "$out/client-system"
ldid -S "$out/client-system"
scp -O "$out/client-system" "$host:$remote/sync-cli"
libs="$remote/Symbols:$remote/libOmniKitMetadataProbe.dylib:$remote/libswift_errno.dylib:$remote/libswiftObservation.dylib:$remote/libswiftSynchronization.dylib"
result=$(ssh "$host" "DYLD_INSERT_LIBRARIES=$libs $remote/sync-cli 2>&1") && { echo "FAIL: expected current crash; got $result"; exit 1; }
case "$result" in *'mutex:read-complete'*'Segmentation fault'*) ;; *) printf 'FAIL: unexpected failure: %s\n' "$result" >&2; exit 1 ;; esac
case "$result" in *'stage:after-mutex'*) printf 'FAIL: function returned despite expected crash\n' >&2; exit 1 ;; esac
echo 'PASS: observed known crash after mutex read before function return'
