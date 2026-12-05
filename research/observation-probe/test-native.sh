#!/bin/sh
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-observation-native
xcrun swiftc -swift-version 5 "$here/test.swift" -o "$out"
"$out"
