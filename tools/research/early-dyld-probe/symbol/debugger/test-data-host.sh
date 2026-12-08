#!/bin/sh
# Owned local data-binding fixture only; no applications or devices.
set -eu
[ "$(uname -m)" = x86_64 ] || { echo 'This fixture only describes macOS x86_64'; exit 2; }
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -- "$here/.." && pwd)
work=$(mktemp -d /tmp/omnikit-dyld-data.XXXXXX)
trap 'rm -rf "$work"' EXIT
case "${OMNIKIT_TEST_MANY_DATA:-0}" in
    0) source="$here/data-client.c"; expected='data: 73 legacy: 1'; min_fixups=1 ;;
    1) source="$here/data-many-client.c"; expected='data references: 2605 legacy: 1'; min_fixups=2605 ;;
    *) echo 'Invalid OMNIKIT_TEST_MANY_DATA value' >&2; exit 2 ;;
esac
xcrun clang -dynamiclib "$here/data-provider.c" -install_name @rpath/libProbe.dylib -o "$work/libProbe.dylib"
xcrun clang "$source" "$work/libProbe.dylib" -Wl,-rpath,"$work" -o "$work/client"
xcrun dyld_info -fixups "$work/client" > "$work/fixups.txt"
count=$(awk '/libProbe\/_omnikit_data/ { n++ } END { print n+0 }' "$work/fixups.txt")
[ "$count" -ge "$min_fixups" ] || { echo "FAIL: only $count data fixups" >&2; exit 1; }
xcrun clang -dynamiclib "$root/old-api.c" -install_name @rpath/libProbe.dylib -o "$work/old.dylib"
xcrun clang -dynamiclib "$here/data-shim.c" -install_name @rpath/libDataShim.dylib -o "$work/libDataShim.dylib"
mv "$work/old.dylib" "$work/libProbe.dylib"
python3 - "$work" <<'PY'
import os, subprocess, sys
root = sys.argv[1]
env = os.environ.copy()
env['DYLD_INSERT_LIBRARIES'] = root + '/libDataShim.dylib'
result = subprocess.run([root + '/client'], env=env, capture_output=True, text=True, timeout=10)
if result.returncode == 0 or 'Symbol not found: _omnikit_data' not in result.stderr:
    raise SystemExit('FAIL: unexpected unredirected control: ' + result.stderr)
PY
before=$(shasum -a 256 "$work/client" | cut -d ' ' -f1)
OMNIKIT_TEST_PROVIDER="$work/libProbe.dylib" OMNIKIT_TEST_INSERTED="$work/libDataShim.dylib" OMNIKIT_TEST_ALIAS_PROVIDER="$work/libDataShim.dylib" \
    xcrun lldb -b -k 'thread backtrace' -k 'process kill' \
    -o "settings set target.env-vars DYLD_INSERT_LIBRARIES=$work/libDataShim.dylib" \
    -o 'process launch --stop-at-entry' -o 'breakpoint set -r restartWithDyldInCache -s dyld' -o continue \
    -o 'breakpoint set --address $rcx' -o continue \
    -o "command script import $here/data_redirect.py" -o 'breakpoint set -r resolveSymbol -s dyld' \
    -o 'breakpoint command add -F data_redirect.redirect 3' -o continue "$work/client" > "$work/lldb.log" 2>&1 || { cat "$work/lldb.log" >&2; exit 1; }
grep -q 'Redirected owned fixture import to namespaced alias' "$work/lldb.log" || { cat "$work/lldb.log" >&2; exit 1; }
grep -Fq "$expected" "$work/lldb.log" || { cat "$work/lldb.log" >&2; exit 1; }
grep -q 'exited with status = 0' "$work/lldb.log" || { cat "$work/lldb.log" >&2; exit 1; }
after=$(shasum -a 256 "$work/client" | cut -d ' ' -f1)
[ "$before" = "$after" ] || { echo 'FAIL: fixture file changed' >&2; exit 1; }
printf 'PASS: %s data fixups resolved through the fixture alias; existing function remains native\n' "$count"
