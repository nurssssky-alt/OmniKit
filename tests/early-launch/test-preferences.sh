#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
binary="$(mktemp /tmp/omnikit-preferences-test.XXXXXX)"
trap 'rm -f "$binary"' EXIT
xcrun clang -fobjc-arc -framework Foundation -framework CoreFoundation \
    -ITweaks/Compatibility/EarlyLaunch \
    tests/early-launch/preferences.m Tweaks/Compatibility/EarlyLaunch/EarlyLaunchPreferences.m -o "$binary"
"$binary"
