#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-static-array-probe
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
"$here/test-device.sh" "$host"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" -dynamiclib "$here/reexport-marker.c" -Wl,-install_name,@rpath/libOmniKitStaticProbe.dylib -Wl,-reexport_library,"$sdk/usr/lib/swift/libswiftCore.tbd" -Xlinker -alias -Xlinker '_$ss19__EmptyArrayStorageCN' -Xlinker '_$ss20__StaticArrayStorageCN' -o "$out/libOmniKitStaticProbe.dylib"
xcrun dyld_info -exports "$out/libOmniKitStaticProbe.dylib" | grep -q '_$ss20__StaticArrayStorageCN.*_$ss19__EmptyArrayStorageCN'
ldid -S "$out/libOmniKitStaticProbe.dylib"
scp -O "$out/libOmniKitStaticProbe.dylib" "$host:/var/jb/tmp/omnikit-static-array-probe/"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'DYLD_INSERT_LIBRARIES=/var/jb/tmp/omnikit-static-array-probe/libOmniKitStaticProbe.dylib /var/jb/tmp/omnikit-static-array-probe/client'" 2>&1)
case "$result" in *'Symbol not found: _$ss20__StaticArrayStorageCN'*'Expected in:'*'/usr/lib/swift/libswiftCore.dylib'*) ;; *) printf 'FAIL: unexpected result: %s\n' "$result" >&2; exit 1 ;; esac
echo 'PASS: inserted re-export alias does not satisfy the existing libswiftCore binding'
