#!/usr/bin/env bash
# Verify the assembled bundle against the frozen stage, without launching it.
set -euo pipefail
stage=${1:?expected frozen stage}
reference=${2:?expected native.txt}
app=${3:?expected output .app}

stage=$(cd "$stage" && pwd)
reference=$(cd "$(dirname "$reference")" && pwd)/$(basename "$reference")
app=$(cd "$app" && pwd)

clients=(effects transition arrays stress combined)
dylibs=(libOmniKitSwiftMetadata.dylib libOmniKitSwiftUI.dylib libOmniKitStaticArrays.dylib)

# Full stage only: every bundled file must exist in the stage and the bundle.
for file in "${clients[@]}" "${dylibs[@]}" Symbols.framework/Symbols; do
    test -f "$stage/$file" && test -f "$app/$file"
done
test -f "$stage/clients.sha256"
test -x "$app/OmniSymbols"
for client in "${clients[@]}"; do test -x "$app/$client"; done

# Canonical manifest: the frozen stage pins exactly these three clients.
( cd "$stage" && sha256sum effects transition combined ) | diff -u "$stage/clients.sha256" -

for file in "${clients[@]}" "${dylibs[@]}" Symbols.framework/Symbols; do
    cmp "$stage/$file" "$app/$file"
done
cmp "$reference" "$app/native.txt"
grep -Fxq 'PASS: effects client' "$app/native.txt"

# Only the three pinned clients link Symbols; arrays and stress do not.
for client in effects transition combined; do
    llvm-objdump --macho --dylibs-used "$app/$client" | grep -F '/System/Library/Frameworks/Symbols.framework/Symbols '
done

echo 'PASS: bundle verified'
