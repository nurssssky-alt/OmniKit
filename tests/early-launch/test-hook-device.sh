#!/bin/sh
set -eu
[ "$#" -ge 1 ] || { echo "Usage: $0 package.deb [ssh-host]" >&2; exit 2; }
package=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
host=${2:-ipad}
root=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
work=$(mktemp -d /tmp/omnikit-hook-test.XXXXXX)
remote=$(ssh "$host" '/var/jb/usr/bin/mktemp -d /var/jb/tmp/omnikit-hook-test.XXXXXX')
fixture=/var/jb/Library/OmniKit/$(basename "$remote").dylib
trap 'rm -rf "$work"; ssh "$host" "rm -f $fixture; for name in errno signal stdio; do if [ -f $remote/created-\$name ]; then rm -f /var/jb/Library/OmniKit/libswift_\$name.dylib; fi; done; if [ -f $remote/created-dir ]; then rmdir /var/jb/Library/OmniKit 2>/dev/null || true; fi; rm -rf $remote"' EXIT
(cd "$work" && tar -xOf "$package" data.tar.lzma | tar -xJf -)
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" -fobjc-arc -framework Foundation -framework CoreFoundation "$root/tests/early-launch/hook-device.m" -o "$work/hook-client"
ldid -S "$work/hook-client"
ssh "$host" "if [ ! -d /var/jb/Library/OmniKit ]; then mkdir -p /var/jb/Library/OmniKit; /var/jb/usr/bin/touch $remote/created-dir; fi; chmod 755 $remote; /var/jb/usr/bin/touch $fixture"
for name in errno signal stdio; do
    target="/var/jb/Library/OmniKit/libswift_$name.dylib"
    if ! ssh "$host" "test -e $target"; then
        scp -O "$work/var/jb/Library/OmniKit/libswift_$name.dylib" "$host:$target" >/dev/null
        ssh "$host" "/var/jb/usr/bin/touch $remote/created-$name"
    fi
done
scp -O "$work/hook-client" "$work/var/jb/Library/MobileSubstrate/DynamicLibraries/OmniKitEarlyLaunch.dylib" "$host:$remote/" >/dev/null
ssh "$host" "/var/jb/usr/bin/su mobile -c 'DYLD_INSERT_LIBRARIES=$remote/OmniKitEarlyLaunch.dylib $remote/hook-client $fixture'"
