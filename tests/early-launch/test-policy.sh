#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
binary="$(mktemp /tmp/omnikit-early-policy-test.XXXXXX)"
trap 'rm -f "$binary"' EXIT
xcrun clang -fobjc-arc -framework Foundation -framework CoreFoundation \
    -DOMNIKIT_EARLY_LIB_DIR='@"/tmp/"' \
    -ITweaks/Compatibility/EarlyLaunch \
    tests/early-launch/main.m Tweaks/Compatibility/EarlyLaunch/EarlyLaunchPolicy.m -o "$binary"
"$binary"
