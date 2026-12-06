#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-foundation-redirect
remote=/var/jb/tmp/omnikit-foundation-redirect
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
make -C "$here" OUT="$out" all
python3 "$here/redirect-fixture.py" "$out/probe"
python3 "$here/redirect-import-fixture.py" "$out/probe" 3
xcrun dyld_info -fixups "$out/probe" | grep -q 'Foundation/_omnikit_foundation_probe'
ldid -S "$out/probe"
cp "$out/probe" "$out/baseline"
python3 "$here/redirect-import-fixture.py" "$out/probe" 1
xcrun dyld_info -fixups "$out/probe" | grep -q 'OmniKitFoundation/_omnikit_foundation_probe'
xcrun dyld_info -fixups "$out/probe" | grep -q 'Foundation/_NSClassFromString'
python3 "$here/add-dependency-fixture.py" "$out/probe"
xcrun dyld_info -fixups "$out/no-adapter" | grep -q 'Foundation/_omnikit_foundation_probe'
if xcrun otool -L "$out/no-adapter" | grep -q 'OmniKitFoundation'; then echo 'FAIL: baseline unexpectedly contains adapter'; exit 1; fi
ldid -S "$out/no-adapter"
xcrun dyld_info -fixups "$out/probe" | grep -q 'OmniKitFoundation/_omnikit_foundation_probe'
xcrun dyld_info -fixups "$out/probe" | grep -q 'Foundation/_NSClassFromString'
ldid -S "$out/probe"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" -dynamiclib "$here/wrapper.c" -Wl,-install_name,@rpath/OmniKitFoundation.dylib -o "$out/OmniKitFoundation.dylib"
ldid -S "$out/OmniKitFoundation.dylib"
ssh "$host" "mkdir -p $remote"
scp -O "$out/probe" "$out/no-adapter" "$out/OmniKitFoundation.dylib" "$host:$remote/"
ssh "$host" "chmod 755 $remote/no-adapter $remote/probe"
baseline=$(ssh "$host" "DYLD_INSERT_LIBRARIES=$remote/OmniKitFoundation.dylib $remote/no-adapter" 2>&1) && { echo "FAIL: baseline unexpectedly launched: $baseline"; exit 1; }
case "$baseline" in *'Symbol not found: _omnikit_foundation_probe'*'Expected in:'*'/System/Library/Frameworks/Foundation.framework/Foundation'*) ;; *) echo "FAIL: unexpected baseline: $baseline"; exit 1 ;; esac
result=$(ssh "$host" "DYLD_INSERT_LIBRARIES=$remote/OmniKitFoundation.dylib $remote/probe" 2>&1)
[ "$result" = 'foundation wrapper probe: 73 1' ] || { echo "FAIL: $result"; exit 1; }
echo 'PASS: redirected fixture import and original Foundation API both work'
