#!/bin/sh
# Unsafe metadata replacement in disposable owned host processes only.
set -eu
[ "$(uname -m)" = x86_64 ] || { echo 'This fixture only describes macOS x86_64'; exit 2; }
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
work=$(mktemp -d /tmp/omnikit-dynamic-class.XXXXXX)
trap 'rm -rf "$work"' EXIT
xcrun clang -fobjc-arc -c "$here/dynamic-class-host.m" -o "$work/factory.o"
xcrun swiftc -O -emit-ir "$here/dynamic-class-host.swift" -o "$work/fixture.ll"
grep -q '__StaticArrayStorageCN.*_swiftImmortalRefCount' "$work/fixture.ll" || { echo 'FAIL: native control did not emit static array storage' >&2; exit 1; }
xcrun swiftc -O -DPROBE_CLASS -emit-ir "$here/dynamic-class-host.swift" -o "$work/candidate.ll"
grep -q '__StaticArrayStorageCN.*_swiftImmortalRefCount' "$work/candidate.ll" || { echo 'FAIL: candidate did not emit static array storage' >&2; exit 1; }
xcrun swiftc -O "$here/dynamic-class-host.swift" "$work/factory.o" -framework Foundation -o "$work/baseline"
xcrun swiftc -O -DPROBE_CLASS "$here/dynamic-class-host.swift" "$work/factory.o" -framework Foundation -o "$work/candidate"
# The candidate keeps the same unsafe metadata; only its bridge is materialized.
cp "$here/dynamic-class-host.swift" "$work/main.swift"
xcrun swiftc -O -DPROBE_CLASS -DMATERIALIZE "$work/main.swift" "$here/materializing-bridge.swift" "$work/factory.o" -framework Foundation -o "$work/materialized"
xcrun dyld_info -imports "$work/materialized" | grep -q '__StaticArrayStorageCN' || { echo 'FAIL: materialized fixture lacks the static storage import' >&2; exit 1; }
python3 - "$work" <<'PY'
import subprocess
import sys
root = sys.argv[1]
baseline = subprocess.run([root + '/baseline'], capture_output=True, text=True, timeout=10)
if baseline.returncode != 0 or 'bridge-ok' not in baseline.stderr:
    raise SystemExit('FAIL: native control did not bridge: ' + baseline.stderr)
candidate = subprocess.run([root + '/candidate'], capture_output=True, text=True, timeout=10)
required = ('class-created', 'metadata-replaced', 'direct-ok', 'converted', 'count-ok')
if candidate.returncode == 0 or any(marker not in candidate.stderr for marker in required) or 'element-accessed' in candidate.stderr:
    raise SystemExit('FAIL: unexpected dynamic-class result: ' + candidate.stderr)
materialized = subprocess.run([root + '/materialized'], capture_output=True, text=True, timeout=10)
if materialized.returncode != 0 or any(marker not in materialized.stderr for marker in required + ('element-accessed', 'bridge-ok')):
    raise SystemExit('FAIL: unexpected materialized result: ' + materialized.stderr)
print('PASS: native bridge and materialized candidate succeed; direct candidate fails at element access')
PY
