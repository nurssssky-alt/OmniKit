#!/bin/sh
# Validate argument forwarding on the host; no device access.
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
binary=$(mktemp "${TMPDIR:-/tmp}/omnikit-opaque-index.XXXXXX")
trap 'rm -f "$binary"' EXIT
# Enable the arm64 guard for this forwarding test only, not for device builds.
case $(uname -s) in
    Darwin) set -- xcrun clang -Wl,-dead_strip ;;
    Linux) set -- clang -Wl,--gc-sections ;;
    *) echo 'Unsupported host' >&2; exit 1 ;;
esac
"$@" -D__aarch64__ -ffunction-sections "$here/adapter.c" "$here/opaque-index-width-test.c" -o "$binary"
"$binary"
echo 'PASS: opaque metadata index retains its upper 32 bits'
