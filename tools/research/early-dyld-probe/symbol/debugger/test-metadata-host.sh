#!/bin/sh
# Owned local fixture only. Do not attach this debugger experiment to apps/devices.
set -eu
[ "$(uname -m)" = x86_64 ] || { echo 'This fixture only describes macOS x86_64'; exit 2; }
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -- "$here/../../../../.." && pwd)
symbol="$root/tools/research/early-dyld-probe/symbol"
adapter="$root/tools/research/swift-metadata-probe/adapter.c"
swiftbin=$(xcrun --find swiftc)
swiftlib=$(dirname "$(dirname "$swiftbin")")/lib/swift/macosx
work=$(mktemp -d /tmp/omnikit-metadata-dyld.XXXXXX)
trap 'rm -rf "$work"' EXIT
xcrun clang -dynamiclib "$here/metadata-provider.c" -install_name @rpath/libProbe.dylib -o "$work/libProbe.dylib"
xcrun clang "$here/metadata-client.c" "$work/libProbe.dylib" -L"$swiftlib" -lswiftCore -Wl,-rpath,"$work" -o "$work/client"
xcrun dyld_info -imports "$work/client" > "$work/imports.txt"
grep -q '_swift_getTypeByMangledNameInContext2  (from libProbe)' "$work/imports.txt"
grep -q '_swift_getTypeByMangledNameInContext  (from libswiftCore)' "$work/imports.txt"
# Enable the adapter's architecture guard only for this x86_64 host control.
xcrun clang -dynamiclib -D__aarch64__ -ffunction-sections "$adapter" "$here/metadata-wrapper.c" -L"$swiftlib" -lswiftCore -Wl,-dead_strip -Wl,-exported_symbol,_omnikit_compat_metadata -install_name @rpath/libMetadataShim.dylib -o "$work/libMetadataShim.dylib"
xcrun dyld_info -imports "$work/libMetadataShim.dylib" > "$work/shim-imports.txt"
grep -q '_swift_getTypeByMangledNameInContext  (from libswiftCore)' "$work/shim-imports.txt"
if grep -q '_swift_getTypeByMangledNameInContext2' "$work/shim-imports.txt"; then
    echo 'FAIL: shim imports the newer runtime symbol instead of its local adapter' >&2; exit 1
fi
xcrun clang -dynamiclib "$symbol/old-api.c" -install_name @rpath/libProbe.dylib -o "$work/old.dylib"
mv "$work/old.dylib" "$work/libProbe.dylib"
python3 - "$work" <<'PY'
import os, subprocess, sys
root = sys.argv[1]
env = os.environ.copy()
env['DYLD_INSERT_LIBRARIES'] = root + '/libMetadataShim.dylib'
result = subprocess.run([root + '/client'], env=env, capture_output=True, text=True, timeout=10)
if result.returncode == 0 or 'Symbol not found: _swift_getTypeByMangledNameInContext2' not in result.stderr:
    raise SystemExit('FAIL: unexpected unredirected control: ' + result.stderr)
PY
before=$(shasum -a 256 "$work/client" | cut -d ' ' -f1)
OMNIKIT_TEST_PROVIDER="$work/libProbe.dylib" OMNIKIT_TEST_INSERTED="$work/libMetadataShim.dylib" OMNIKIT_TEST_ALIAS_PROVIDER="$work/libMetadataShim.dylib" \
    xcrun lldb -b -k 'thread backtrace' -k 'process kill' \
    -o "settings set target.env-vars DYLD_INSERT_LIBRARIES=$work/libMetadataShim.dylib" \
    -o 'process launch --stop-at-entry' -o 'breakpoint set -r restartWithDyldInCache -s dyld' -o continue \
    -o 'breakpoint set --address $rcx' -o continue \
    -o "command script import $here/metadata_redirect.py" -o 'breakpoint set -r resolveSymbol -s dyld' \
    -o 'breakpoint command add -F metadata_redirect.redirect 3' -o continue "$work/client" > "$work/lldb.log" 2>&1 || { cat "$work/lldb.log" >&2; exit 1; }
grep -q 'Redirected owned fixture import to namespaced alias' "$work/lldb.log" || { cat "$work/lldb.log" >&2; exit 1; }
grep -q 'PASS: metadata and legacy calls' "$work/lldb.log" || { cat "$work/lldb.log" >&2; exit 1; }
grep -q 'exited with status = 0' "$work/lldb.log" || { cat "$work/lldb.log" >&2; exit 1; }
after=$(shasum -a 256 "$work/client" | cut -d ' ' -f1)
[ "$before" = "$after" ] || { echo 'FAIL: fixture file changed' >&2; exit 1; }
echo 'PASS: redirected metadata adapter agrees with the native runtime for the tested names'
