#!/bin/sh
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -- "$here/../../.." && pwd)
out=${OUT:-/tmp/omnikit-sync-probe}
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
mkdir -p "$out"
xcrun swiftc -target arm64-apple-ios15.0 -sdk "$sdk" -enable-experimental-feature RawLayout -enable-experimental-feature StaticExclusiveOnly -module-name Synchronization -emit-library -enable-library-evolution "$root/Tweaks/Compatibility/Synchronization/Sources/Metadata.swift" -Xlinker -install_name -Xlinker /usr/lib/swift/libswiftSynchronization.dylib -o "$out/libswiftSynchronization.dylib"
xcrun otool -D "$out/libswiftSynchronization.dylib" | grep -qx '/usr/lib/swift/libswiftSynchronization.dylib'
nm -gU "$out/libswiftSynchronization.dylib" > "$out/exports.txt"
python3 - "$root/docs/research/claude-synchronization-imports.json" "$out/exports.txt" <<'PY'
import json, sys
with open(sys.argv[1]) as source:
    report = json.load(source)
main = next(image for image in report['images'] if image['image'] == 'Claude')
required = {item['name'] for item in main['imports'] if not item['weak_only']}
with open(sys.argv[2]) as source:
    exports = {line.split()[-1] for line in source if line.split()}
missing = sorted(required - exports)
if missing:
    raise SystemExit('Missing exports: ' + ', '.join(missing))
print(f'PASS: {len(required)} Claude main-image names exported')
PY
