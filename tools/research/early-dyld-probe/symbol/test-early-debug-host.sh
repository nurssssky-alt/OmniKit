#!/bin/sh
# Owned local fixture only. Do not attach this probe to apps or devices.
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/omnikit-early-debug.XXXXXX")
trap 'rm -rf "$work"' EXIT
xcrun clang -dynamiclib "$here/new-api.c" -install_name @rpath/libProbe.dylib -o "$work/libProbe.dylib"
xcrun clang "$here/main.c" "$work/libProbe.dylib" -Wl,-rpath,"$work" -o "$work/client"
xcrun clang -dynamiclib "$here/old-api.c" -install_name @rpath/libProbe.dylib -o "$work/old.dylib"
mv "$work/old.dylib" "$work/libProbe.dylib"
# This only inspects the initial stop; no debugger commands modify the process.
xcrun lldb -b -o 'process launch --stop-at-entry' -o 'thread backtrace' -o 'process kill' "$work/client" > "$work/lldb.log" 2>&1 || { cat "$work/lldb.log" >&2; exit 1; }
grep -q 'dyld`_dyld_start' "$work/lldb.log" || { cat "$work/lldb.log" >&2; exit 1; }
if "$work/client" > "$work/missing.log" 2>&1; then
    echo 'FAIL: missing-symbol control unexpectedly launched' >&2
    exit 1
fi
grep -q 'Symbol not found: _omnikit_new' "$work/missing.log" || { cat "$work/missing.log" >&2; exit 1; }
echo 'PASS: debugger stopped at dyld entry; ordinary launch reports missing symbol'
