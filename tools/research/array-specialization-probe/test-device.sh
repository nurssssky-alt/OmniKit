#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-array-wrapper
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
mkdir -p "$out"
xcrun swiftc -O -target arm64-apple-ios15.0 -sdk "$sdk" "$here/adapter.swift" "$here/main.swift" -o "$out/client"
ldid -S "$out/client"
ssh "$host" 'mkdir -p /var/jb/tmp/omnikit-array-wrapper'
scp -O "$out/client" "$host:/var/jb/tmp/omnikit-array-wrapper/"
result=$(ssh "$host" '/var/jb/usr/bin/su mobile -c /var/jb/tmp/omnikit-array-wrapper/client' 2>&1)
[ "$result" = 'PASS: AnyObject reserve wrapper preserves copy and append' ] || { printf 'FAIL: %s\n' "$result" >&2; exit 1; }
echo 'PASS: limited AnyObject array reserve control'
