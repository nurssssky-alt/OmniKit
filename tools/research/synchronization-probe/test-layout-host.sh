#!/bin/sh
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=${OUT:-/tmp/omnikit-sync-layout}
mkdir -p "$out"
xcrun swiftc "$here/Layout.swift" -o "$out/native"
xcrun swiftc -module-name Synchronization -emit-library -emit-module -enable-experimental-feature RawLayout -enable-experimental-feature StaticExclusiveOnly -enable-library-evolution "$here/../../../Tweaks/Compatibility/Synchronization/Sources/Metadata.swift" -emit-module-path "$out/Synchronization.swiftmodule" -o "$out/libSynchronization.dylib"
xcrun swiftc -I "$out" -L "$out" -lSynchronization "$here/Layout.swift" -o "$out/fixture"
"$out/native" > "$out/native.txt"
DYLD_LIBRARY_PATH="$out" "$out/fixture" > "$out/fixture.txt"
diff -u "$out/native.txt" "$out/fixture.txt"
cat "$out/fixture.txt"
