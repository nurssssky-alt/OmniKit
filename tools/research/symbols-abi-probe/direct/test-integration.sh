#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[[ $# == 4 ]] || { echo "Usage: $0 direct.dylib normal.dylib package.deb sdk-clients" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
sha256sum "$4/arrays.o" "$4/stress.o" > "$work/hashes"
bash "$here/build.sh" "$1" "$work/control.app"
llvm-objdump --macho --dylibs-used "$work/control.app/OmniDirect" > "$work/control"
if grep -Eq 'libOmniKit(StaticArrays|SwiftMetadata)' "$work/control"; then exit 1; fi
bash "$here/build.sh" "$1" "$work/full.app" "$3" "$4"
llvm-nm -gUj "$work/full.app/OmniDirect" > "$work/definitions"
for symbol in _main _ODarrays _ODstress; do grep -Fxq "$symbol" "$work/definitions"; done
if bash "$here/build.sh" "$2" "$work/normal.app" > "$work/log" 2>&1; then exit 1; fi
grep -F 'does not define _OmniKitDirectCheck' "$work/log"
cp "$4/stress.o" "$work/arrays.o"
cp "$4/arrays.o" "$work/stress.o"
if bash "$here/build.sh" "$1" "$work/swapped.app" "$3" "$work" > "$work/log" 2>&1; then exit 1; fi
grep -F 'wrong Swift module for arrays' "$work/log"
sha256sum -c "$work/hashes"
echo 'PASS · Direct isolation, integration, negative controls and unchanged SDK objects'
