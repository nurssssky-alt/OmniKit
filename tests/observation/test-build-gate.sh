#!/bin/sh
# Build both Observation variants locally and verify the opt-in boundary.
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
theos=${THEOS:-/Users/nurssssky/theos}
module="$root/Tweaks/Compatibility/Observation"
log=$(mktemp "${TMPDIR:-/tmp}/omnikit-observation-gate.XXXXXX")
trap 'rm -f "$log"' EXIT
build() {
    if ! THEOS="$theos" OMNIKIT_EXPERIMENTAL_ASYNC_OBSERVATION="$1" make -C "$module" THEOS_PACKAGE_SCHEME=rootless ARCHS=arm64 "TARGET=iphone:clang:$2:15.0" all >"$log" 2>&1; then
        cat "$log" >&2
        exit 1
    fi
}
check_default() {
    if nm -gU "$module/.theos/obj/debug/libswiftObservation.dylib" | grep -q '\$s11Observation12Observations'; then
        echo 'FAIL: async Observation present in default build' >&2
        exit 1
    fi
}
build 0 16.5
check_default
build 1 26.5
python3 - "$root" "$module/.theos/obj-async/debug/libswiftObservation.dylib" <<'PY'
import json
import subprocess
import sys
from pathlib import Path
root, library = Path(sys.argv[1]), sys.argv[2]
report = json.loads((root / 'docs/research/claude-observation-coverage-2026-12-08.json').read_text())
exports = {line.split()[-1] for line in subprocess.check_output(['nm', '-gU', library], text=True).splitlines() if line.split()}
missing = set(report['missing_weak_only']) - exports
if missing:
    raise SystemExit('FAIL: missing expected async exports: ' + ', '.join(sorted(missing)))
PY
build 0 16.5
check_default
echo 'PASS: default excludes async exports before and after the opt-in build'
