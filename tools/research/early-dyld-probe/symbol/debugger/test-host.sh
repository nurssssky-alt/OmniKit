#!/bin/sh
# LLDB modifies registers of a locally built fixture only; never use on apps/devices.
set -eu
[ "$(uname -m)" = x86_64 ] || { echo 'This fixture only describes macOS x86_64'; exit 2; }
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -- "$here/.." && pwd)
work=$(mktemp -d /tmp/omnikit-dyld-redirect.XXXXXX)
trap 'rm -rf "$work"' EXIT
xcrun clang -dynamiclib "$root/new-api.c" -install_name @rpath/libProbe.dylib -o "$work/libProbe.dylib"
xcrun clang "$here/client.c" "$work/libProbe.dylib" -Wl,-rpath,"$work" -o "$work/client"
xcrun clang -dynamiclib "$root/old-api.c" -install_name @rpath/libProbe.dylib -o "$work/old.dylib"
xcrun clang -dynamiclib "$here/shim.c" -install_name @rpath/libFlatShim.dylib -o "$work/libFlatShim.dylib"
mv "$work/old.dylib" "$work/libProbe.dylib"
python3 - "$work" <<'PY'
import os, subprocess, sys
root = sys.argv[1]
env = os.environ.copy()
env['DYLD_INSERT_LIBRARIES'] = root + '/libFlatShim.dylib'
result = subprocess.run([root + '/client'], env=env, capture_output=True, text=True, timeout=10)
if result.returncode == 0 or 'Symbol not found: _omnikit_new' not in result.stderr:
    raise SystemExit('FAIL: unexpected no-debugger control: ' + result.stderr)
PY
before=$(shasum -a 256 "$work/client" | cut -d ' ' -f1)
xcrun lldb -b -k 'thread backtrace' -k 'process kill' \
    -o "settings set target.env-vars DYLD_INSERT_LIBRARIES=$work/libFlatShim.dylib" \
    -o 'process launch --stop-at-entry' \
    -o 'breakpoint set -r restartWithDyldInCache -s dyld' -o continue \
    -o 'breakpoint set --address $rcx' -o continue \
    -o "command script import $here/flat_redirect.py" \
    -o 'breakpoint set -r resolveSymbol -s dyld' \
    -o 'breakpoint command add -F flat_redirect.redirect 3' -o continue "$work/client" > "$work/lldb.log" 2>&1 || { cat "$work/lldb.log" >&2; exit 1; }
grep -q 'Redirected owned fixture import to flat lookup' "$work/lldb.log" || { cat "$work/lldb.log" >&2; exit 1; }
grep -q 'new: 73 legacy: 1' "$work/lldb.log" || { cat "$work/lldb.log" >&2; exit 1; }
grep -q 'exited with status = 0' "$work/lldb.log" || { cat "$work/lldb.log" >&2; exit 1; }
after=$(shasum -a 256 "$work/client" | cut -d ' ' -f1)
[ "$before" = "$after" ] || { echo 'FAIL: fixture file changed' >&2; exit 1; }
echo 'PASS: injected shim alone fails; debugger redirects one import; existing import and fixture file are unchanged'
