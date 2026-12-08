#!/bin/sh
# Validate argument forwarding on this Mac; no device access.
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
binary=$(mktemp "${TMPDIR:-/tmp}/omnikit-opaque-index.XXXXXX")
trap 'rm -f "$binary"' EXIT
# This enables the experiment's arm64 guard only for this host-side C ABI test.
xcrun clang -D__aarch64__ -ffunction-sections -Wl,-dead_strip "$here/adapter.c" "$here/opaque-index-width-test.c" -o "$binary"
"$binary"
echo 'PASS: opaque metadata index retains its upper 32 bits'
