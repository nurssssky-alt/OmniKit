#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
local_dir=/tmp/omnikit-foundation-explicit
remote=/var/jb/tmp/omnikit-foundation-explicit
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
mkdir -p "$local_dir"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" -dynamiclib "$here/wrapper.c" -Wl,-install_name,@rpath/libOmniKitFoundationProbe.dylib -o "$local_dir/libOmniKitFoundationProbe.dylib"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" -fobjc-arc "$here/explicit-main.m" "$local_dir/libOmniKitFoundationProbe.dylib" -framework Foundation -Wl,-rpath,@loader_path -o "$local_dir/probe"
ldid -S "$local_dir/libOmniKitFoundationProbe.dylib"
ldid -S "$local_dir/probe"
ssh "$host" "mkdir -p $remote"
scp -O "$local_dir/probe" "$local_dir/libOmniKitFoundationProbe.dylib" "$host:$remote/"
result=$(ssh "$host" "$remote/probe")
[ "$result" = 'explicit adapter: 73 foundation: 1' ] || { echo "FAIL: $result"; exit 1; }
echo 'PASS: explicit adapter symbol and system Foundation coexist'
