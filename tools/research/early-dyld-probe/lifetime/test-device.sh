#!/bin/sh
# Only uses an owned disposable process. Never injects into SpringBoard.
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/../../../.." && pwd)
host=${1:-ipad}
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
theos=${THEOS:-/Users/nurssssky/theos}
work=$(mktemp -d /tmp/omnikit-hook-lifetime.XXXXXX)
remote=$(ssh "$host" '/var/jb/usr/bin/mktemp -d /var/jb/tmp/omnikit-hook-lifetime.XXXXXX')
trap 'rm -rf "$work"; ssh "$host" "rm -rf $remote"' EXIT
THEOS="$theos" make -C "$root/Tweaks/Compatibility/EarlyLaunch" \
    THEOS_PACKAGE_SCHEME=rootless ARCHS=arm64 TARGET=iphone:clang:16.5:15.0 all
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" -fobjc-arc \
    -framework Foundation -framework CoreFoundation "$(dirname "$0")/main.m" -o "$work/client"
ldid -S "$work/client"
ssh "$host" "chmod 755 $remote; chown mobile $remote"
scp -O "$work/client" "$host:$remote/" >/dev/null
for mode in restore unrestored restore-unlink unrestored-unlink; do
    scp -O "$root/Tweaks/Compatibility/EarlyLaunch/.theos/obj/debug/OmniKitEarlyLaunch.dylib" "$host:$remote/$mode.dylib" >/dev/null
    echo "Testing $mode in a disposable process"
    ssh "$host" "/var/jb/usr/bin/su mobile -c '$remote/client $remote/$mode.dylib $mode'"
done
