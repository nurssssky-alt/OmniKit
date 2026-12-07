#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
host=${1:-ipad}
work=$(mktemp -d /tmp/omnikit-selection-device.XXXXXX)
remote=$(ssh "$host" '/var/jb/usr/bin/mktemp -d /var/jb/tmp/omnikit-selection-device.XXXXXX')
trap 'rm -rf "$work"; ssh "$host" "rm -rf $remote"' EXIT
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" -fobjc-arc -framework Foundation \
    -ITweaks/Compatibility/EarlyLaunch tests/early-launch/swift-darwin-selection-device.m \
    Tweaks/Compatibility/EarlyLaunch/SwiftDarwinSelection.m -o "$work/selection"
ldid -S "$work/selection"
ssh "$host" "chmod 755 $remote"
scp -O "$work/selection" "$host:$remote/selection" >/dev/null
ssh "$host" "/var/jb/usr/bin/su mobile -c '$remote/selection'"
