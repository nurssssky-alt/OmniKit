#!/bin/sh
# Compare the system module and the isolated experimental module on the Mac.
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -- "$here/../../.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/omnikit-observations-host.XXXXXX")
trap 'rm -rf "$work"' EXIT
xcrun swiftc -parse-as-library "$here/host-client.swift" -o "$work/native"
python3 "$here/adapt.py" "$here/Observations.swift" "$work/Adapted.swift"
xcrun clang -c "$root/Tweaks/Compatibility/Observation/Bridge.c" -o "$work/Bridge.o"
xcrun swiftc -emit-library -emit-module -module-name Observation -enable-library-evolution -swift-version 5 "$root"/Tweaks/Compatibility/Observation/Sources/*.swift "$work/Adapted.swift" "$work/Bridge.o" -Xlinker -install_name -Xlinker @rpath/libswiftObservation.dylib -o "$work/libswiftObservation.dylib" >"$work/build.log" 2>&1 || { cat "$work/build.log"; exit 1; }
xcrun swiftc -parse-as-library -I "$work" "$work/libswiftObservation.dylib" -Xlinker -rpath -Xlinker "$work" "$here/host-client.swift" -o "$work/candidate"
xcrun otool -L "$work/candidate" | grep -q '@rpath/libswiftObservation.dylib' || { echo 'FAIL: candidate is not linked to the experimental library' >&2; exit 1; }
python3 - "$work/native" "$work/candidate" <<'PYCODE'
import subprocess
import sys
expected = "PASS: iterators, cancellation, errors, finish, actors and generic iteration\n"
for path in sys.argv[1:]:
    result = subprocess.run([path], capture_output=True, text=True, timeout=10, check=True)
    if result.stdout != expected:
        raise SystemExit(f"unexpected output from {path}: {result.stdout!r} {result.stderr!r}")
    print(f"{path.rsplit('/', 1)[-1]}: {result.stdout}", end="")
PYCODE
