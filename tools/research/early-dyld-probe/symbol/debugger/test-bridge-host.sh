#!/bin/sh
# Owned local fixture only: unsafe metadata substitution and LLDB register edits.
set -eu
[ "$(uname -m)" = x86_64 ] || { echo 'This fixture only describes macOS x86_64'; exit 2; }
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -- "$here/../../../../.." && pwd)
fixture="$root/tools/research/static-array-probe"
work=$(mktemp -d /tmp/omnikit-bridge-dyld.XXXXXX)
trap 'rm -rf "$work"' EXIT
case "${OMNIKIT_TEST_BRIDGE_TYPE:-string}" in
    string) type_flag='' ;;
    int) type_flag='-DINTEGER' ;;
    *) echo 'Invalid bridge test type' >&2; exit 2 ;;
esac
xcrun clang -fobjc-arc -c "$fixture/dynamic-class-host.m" -o "$work/factory.o"
xcrun swiftc -O -DPROBE_CLASS $type_flag "$fixture/dynamic-class-host.swift" "$work/factory.o" -framework Foundation -o "$work/client"
xcrun swiftc -emit-library -O "$fixture/materializing-bridge.swift" -module-name OmniBridge -Xlinker -install_name -Xlinker @rpath/libOmniBridge.dylib -o "$work/libOmniBridge.dylib"
xcrun dyld_info -imports "$work/client" > "$work/client-imports"
xcrun dyld_info -imports "$work/libOmniBridge.dylib" > "$work/shim-imports"
grep -q '_\$sSa10FoundationE19_bridgeToObjectiveCSo7NSArrayCyF  (from Foundation)' "$work/client-imports"
grep -q '_\$sSa10FoundationE19_bridgeToObjectiveCSo7NSArrayCyF  (from Foundation)' "$work/shim-imports"
xcrun dyld_info -linked_dylibs "$work/client" > "$work/client-libs"
xcrun dyld_info -linked_dylibs "$work/libOmniBridge.dylib" > "$work/shim-libs"
python3 - "$work" <<'PY'
import os, subprocess, sys
root = sys.argv[1]
def paths(file):
    lines = open(root + '/' + file).read().splitlines()
    return [line.split()[-1] for line in lines if line.split() and line.split()[-1].startswith(('/usr/lib/', '/System/Library/', '@rpath/'))]
foundation = '/System/Library/Frameworks/Foundation.framework/Versions/C/Foundation'
if paths('client-libs')[0] != foundation or paths('shim-libs')[1] != foundation:
    raise SystemExit('FAIL: unexpected Foundation dependency ordinals')
env = os.environ.copy()
env['DYLD_INSERT_LIBRARIES'] = root + '/libOmniBridge.dylib'
result = subprocess.run([root + '/client'], env=env, capture_output=True, text=True, timeout=10)
if result.returncode == 0 or 'count-ok' not in result.stderr or 'element-accessed' in result.stderr:
    raise SystemExit('FAIL: unexpected unredirected fixture result: ' + result.stderr)
PY
before=$(shasum -a 256 "$work/client" | cut -d ' ' -f1)
xcrun lldb -b -k 'thread backtrace' -k 'process kill' \
    -o "settings set target.env-vars DYLD_INSERT_LIBRARIES=$work/libOmniBridge.dylib" \
    -o 'process launch --stop-at-entry' -o 'breakpoint set -r restartWithDyldInCache -s dyld' -o continue \
    -o 'breakpoint set --address $rcx' -o continue \
    -o "command script import $here/bridge_redirect.py" -o 'breakpoint set -r resolveSymbol -s dyld' \
    -o 'breakpoint command add -F bridge_redirect.redirect 3' -o continue "$work/client" > "$work/lldb.log" 2>&1 || { cat "$work/lldb.log" >&2; exit 1; }
grep -q 'Redirected owned Foundation bridge' "$work/lldb.log" || { cat "$work/lldb.log" >&2; exit 1; }
grep -q 'bridge-ok' "$work/lldb.log" || { cat "$work/lldb.log" >&2; exit 1; }
grep -q 'exited with status = 0' "$work/lldb.log" || { cat "$work/lldb.log" >&2; exit 1; }
after=$(shasum -a 256 "$work/client" | cut -d ' ' -f1)
[ "$before" = "$after" ] || { echo 'FAIL: fixture file changed' >&2; exit 1; }
printf 'PASS: Foundation bridge redirected for %s; executable unchanged\n' "${OMNIKIT_TEST_BRIDGE_TYPE:-string}"
