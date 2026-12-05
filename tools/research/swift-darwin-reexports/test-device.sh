#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
make -C "$here"
xcrun clang -target arm64-apple-ios15.0 -isysroot "${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}" "$here/test.c" -o /tmp/omnikit-swift-reexports/test
ldid -S /tmp/omnikit-swift-reexports/test
ssh "$host" 'mkdir -p /var/jb/tmp/omnikit-swift-reexports'
scp -O /tmp/omnikit-swift-reexports/libswift_errno.dylib /tmp/omnikit-swift-reexports/libswift_signal.dylib /tmp/omnikit-swift-reexports/libswift_stdio.dylib /tmp/omnikit-swift-reexports/test "$host:/var/jb/tmp/omnikit-swift-reexports/"
result=$(ssh "$host" '/var/jb/usr/bin/su mobile -c /var/jb/tmp/omnikit-swift-reexports/test')
printf '%s\n' "$result"
[ "$result" = 'PASS: six Swift exports resolve to the original libswiftDarwin addresses' ]
