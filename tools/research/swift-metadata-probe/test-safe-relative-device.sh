#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-safe-relative
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" "$here/safe-relative.c" "$here/safe-relative-test.c" -o "$out"
ldid -S "$out"
scp -O "$out" "$host:/var/jb/tmp/omnikit-safe-relative"
# Avoid su here: it can hide a signal from the child process.
ssh "$host" /var/jb/tmp/omnikit-safe-relative
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" "$here/safe-relative.c" "$here/cell-metadata.c" "$here/cell-invalid-test.c" -o "$out-cell"
ldid -S "$out-cell"
scp -O "$out-cell" "$host:/var/jb/tmp/omnikit-cell-invalid"
ssh "$host" /var/jb/tmp/omnikit-cell-invalid
echo 'PASS: valid and invalid relative pointers and invalid Cell inputs' 
