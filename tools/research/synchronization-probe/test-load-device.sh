#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=${OUT:-/tmp/omnikit-sync-probe}
remote=/var/jb/tmp/omnikit-sync-probe
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
"$here/test-names.sh"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" "$here/load.c" -o "$out/load"
ldid -S "$out/load"
ldid -S "$out/libswiftSynchronization.dylib"
ssh "$host" "mkdir -p $remote"
scp -O "$out/load" "$out/libswiftSynchronization.dylib" "$host:$remote/"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c '$remote/load $remote/libswiftSynchronization.dylib'")
[ "$result" = 'PASS: dlopen' ] || { printf 'FAIL: %s\n' "$result" >&2; exit 1; }
printf '%s\n' "$result"
