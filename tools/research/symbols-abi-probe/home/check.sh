#!/usr/bin/env bash
# Verify the app against the original frozen stage, without launching it.
set -euo pipefail
stage=${1:?expected frozen stage}
reference=${2:?expected native.txt}
app=${3:?expected output .app}
(cd "$app" && sha256sum effects) | grep -Fx -f "$stage/clients.sha256"
for file in effects Symbols.framework/Symbols libOmniKitSwiftMetadata.dylib; do
    cmp "$stage/$file" "$app/$file"
done
cmp "$reference" "$app/native.txt"
grep -Fxq 'PASS: effects client' "$app/native.txt"
test -x "$app/OmniSymbols"
test -x "$app/effects"
llvm-objdump --macho --dylibs-used "$app/effects" |
    grep -F '/System/Library/Frameworks/Symbols.framework/Symbols '
echo 'PASS: frozen client, system dependency, adapter and reference verified'
