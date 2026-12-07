#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
binary="$(mktemp /tmp/omnikit-swift-selection-test.XXXXXX)"
trap 'rm -f "$binary"' EXIT
xcrun clang -fobjc-arc -framework Foundation \
    -ITweaks/Compatibility/EarlyLaunch \
    tests/early-launch/swift-darwin-selection.m Tweaks/Compatibility/EarlyLaunch/SwiftDarwinSelection.m -o "$binary"
"$binary"
