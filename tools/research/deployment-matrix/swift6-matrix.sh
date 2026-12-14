#!/usr/bin/env bash
# Compile one identical Swift source for three deployment targets at -Onone
# and -O with Xcode's Swift, and record the undefined runtime imports.
#
# Usage: swift6-matrix.sh <output-dir>
#
# Prints summary.table.txt and writes summary.json. Links nothing, runs
# nothing, needs no device or simulator.
set -euo pipefail

[[ $# -eq 1 ]] || { echo "usage: $0 <output-dir>" >&2; exit 2; }
here="$(cd "$(dirname "$0")" && pwd)"
out="$1"
mkdir -p "$out"
src="$here/matrix.swift"
sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
sdk_version="$(xcrun --sdk iphoneos --show-sdk-version)"

json="["
first=1
{
    printf '%-16s %-7s %-6s %-8s %s\n' config opt minos sdk 'undefined swift runtime imports'
    printf '%-16s %-7s %-6s %-8s %s\n' ------ --- ----- --- '-------------------------------'
    for target in 16.0 17.0 18.0; do
        for opt in -Onone -O; do
            label="ios${target}${opt}"
            object="$out/$label.o"
            xcrun swiftc -target "arm64-apple-ios${target}" -sdk "$sdk" \
                "$opt" -c -o "$object" "$src" 2>"$out/$label.log"
            imports="$(xcrun nm -u "$object" | awk '{print $NF}' \
                | grep -E '^(_swift_|_\$s)' | sort -u || true)"
            minos="$(xcrun vtool -show-build "$object" | awk '/minos/{print $2}')"
            count="$(grep -cE '.+' <<<"$imports" || true)"
            printf '%-16s %-7s %-6s %-8s %s\n' "$label" "$opt" "$minos" "$sdk_version" \
                "$(tr '\n' ' ' <<<"$imports")"
            [[ $first == 1 ]] || json+=","
            first=0
            json+="$(python3 - "$label" "$target" "$opt" "$minos" "$sdk_version" "$object" "$imports" <<'PY'
import json, os, sys
label, target, opt, minos, sdk, obj, imports = sys.argv[1:]
print(json.dumps({
    "config": label, "target": target, "opt": opt, "minos": minos, "sdk": sdk,
    "bytes": os.path.getsize(obj),
    "undefined": [n for n in imports.split() if n],
}))
PY
)"
        done
    done
} | tee "$out/summary.table.txt"
printf '%s]' "$json" | python3 -c 'import json,sys; json.dump({"compiler":"xcode","configs":json.loads(sys.stdin.read())}, open(sys.argv[1], "w"), indent=2)' "$out/summary.json"
echo "wrote $out/summary.json"
