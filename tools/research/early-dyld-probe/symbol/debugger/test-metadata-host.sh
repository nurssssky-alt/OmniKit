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
# A real system-cache dependency must not be declared absent just because the
# corresponding loose file does not exist on the host.
if [ ! -e /usr/lib/swift/libswiftCore.dylib ]; then
    xcrun clang "$here/metadata-client.c" -L"$swiftlib" -lswiftCore "$work/libProbe.dylib" -Wl,-rpath,"$work" -o "$work/cache-client"
    xcrun dyld_info -linked_dylibs "$work/cache-client" > "$work/cache-linked.txt"
    python3 - "$work/cache-linked.txt" <<'PYCODE'
import sys
lines = open(sys.argv[1]).read().splitlines()
paths = [line.strip() for line in lines if line.strip().startswith(('/usr/lib/', '@rpath/'))]
if not paths or paths[0] != '/usr/lib/swift/libswiftCore.dylib':
    raise SystemExit('FAIL: SwiftCore is not the first linked dependency')
PYCODE
    xcrun dyld_info -imports "$work/cache-client" | grep -q '_swift_getTypeByMangledNameInContext2  (from libswiftCore)'
    OMNIKIT_TEST_PROVIDER=/usr/lib/swift/libswiftCore.dylib OMNIKIT_TEST_INSERTED="$work/libMetadataShim.dylib" OMNIKIT_TEST_ALIAS_PROVIDER="$work/libMetadataShim.dylib" \
        xcrun lldb -b -k 'thread backtrace' -k 'process kill' \
        -o "settings set target.env-vars DYLD_INSERT_LIBRARIES=$work/libMetadataShim.dylib" \
        -o 'process launch --stop-at-entry' -o 'breakpoint set -r restartWithDyldInCache -s dyld' -o continue \
        -o 'breakpoint set --address $rcx' -o continue \
        -o "command script import $here/metadata_redirect.py" -o 'breakpoint set -r resolveSymbol -s dyld' \
        -o 'breakpoint command add -F metadata_redirect.redirect 3' -o continue "$work/cache-client" > "$work/cache.log" 2>&1 || { cat "$work/cache.log" >&2; exit 1; }
    # Check what LLDB knows at the resolver breakpoint, before main.
    xcrun lldb -b -k 'thread backtrace' -k 'process kill' \
        -o 'process launch --stop-at-entry' -o 'breakpoint set -r restartWithDyldInCache -s dyld' -o continue \
        -o 'breakpoint set --address $rcx' -o continue \
        -o "command script import $here/observe_cache.py" -o 'breakpoint set -r resolveSymbol -s dyld' \
        -o 'breakpoint command add -F observe_cache.inspect 3' -o continue "$work/cache-client" > "$work/early-cache.log" 2>&1 || { cat "$work/early-cache.log" >&2; exit 1; }
    grep -q 'EARLY_CACHE_IMAGE_UNREGISTERED' "$work/early-cache.log" || { cat "$work/early-cache.log" >&2; exit 1; }
    grep -q 'PASS: metadata and legacy calls' "$work/early-cache.log" || { cat "$work/early-cache.log" >&2; exit 1; }
    # The following private-method probe runs only in the owned macOS fixture.
    xcrun lldb -b -k 'thread backtrace' -k 'process kill' \
        -o 'process launch --stop-at-entry' -o 'breakpoint set -r restartWithDyldInCache -s dyld' -o continue \
        -o 'breakpoint set --address $rcx' -o continue \
        -o "command script import $here/provider_identity.py" -o 'breakpoint set -r resolveSymbol -s dyld' \
        -o 'breakpoint command add -F provider_identity.stop 3' -o continue \
        -o 'script provider_identity.inspect(lldb.frame)' -o 'process kill' "$work/cache-client" > "$work/provider.log" 2>&1 || { cat "$work/provider.log" >&2; exit 1; }
    grep -q 'PASS: early dyld provider UUID matches local cache export' "$work/provider.log" || { cat "$work/provider.log" >&2; exit 1; }
    # Compare the cache UUID reported by dyld_info with the actual image in
    # the owned process. This happens after binding and is not launch routing.
    xcrun lldb -b -o 'breakpoint set --name main' -o run -o 'image list' -o 'process kill' "$work/cache-client" > "$work/images.log" 2>&1 || { cat "$work/images.log" >&2; exit 1; }
    PYTHONPATH="$here" python3 - "$work/images.log" <<'PYCODE'
import re
import sys
from host_cache_exports import availability
text = open(sys.argv[1]).read()
pattern = r'([0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12})\s+0x[0-9a-fA-F]+\s+/usr/lib/swift/libswiftCore\.dylib'
matches = re.findall(pattern, text)
if len(matches) != 1:
    raise SystemExit('FAIL: cannot identify the runtime image UUID')
path = '/usr/lib/swift/libswiftCore.dylib'
if availability(path, '_swift_getTypeByMangledNameInContext2', matches[0]) is not True:
    raise SystemExit('FAIL: existing cache export not found')
if availability(path, '_omnikit_intentionally_absent_fixture', matches[0]) is not False:
    raise SystemExit('FAIL: expected absent cache export')
if availability(path, '_swift_getTypeByMangledNameInContext2', '00000000-0000-0000-0000-000000000000') is not None:
    raise SystemExit('FAIL: UUID mismatch was not treated as unknown')
print('PASS: local cache lookup matches the runtime image UUID')
PYCODE
    grep -q 'Preserving fixture import: provider availability uncertain' "$work/cache.log" || { cat "$work/cache.log" >&2; exit 1; }
    grep -q 'PASS: metadata and legacy calls' "$work/cache.log" || { cat "$work/cache.log" >&2; exit 1; }
    if grep -q 'Redirected owned fixture import to namespaced alias' "$work/cache.log"; then
        echo 'FAIL: redirected an unexamined system-cache symbol' >&2; exit 1
    fi
else
    echo 'SKIP: SwiftCore is available as a loose file on this host'
fi
echo 'PASS: redirected metadata adapter agrees with the native runtime for the tested names'
