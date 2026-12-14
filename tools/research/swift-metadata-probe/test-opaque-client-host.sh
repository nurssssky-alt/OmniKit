#!/usr/bin/env bash
# Linux control: exercise Swift's own runtime, not the iOS adapter.
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc -emit-library -enable-library-evolution -emit-module -module-name OpaqueProbe \
    OpaqueProvider.swift -emit-module-path "$work/OpaqueProbe.swiftmodule" \
    -o "$work/libOpaqueProbe.so"
for mode in -Onone -O; do
    swiftc "$mode" -I "$work" -L "$work" -lOpaqueProbe OpaqueClient.swift -o "$work/client"
    nm -D --undefined-only "$work/client" > "$work/imports"
    for factory in makeGenericB0 makeB0; do
        grep -Eq "OpaqueProbe[0-9]+${factory}.*FQOMQ$" "$work/imports"
    done
    result=$(LD_LIBRARY_PATH="$work${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" "$work/client")
    [[ $result == 'PASS: opaque conformance' ]]
    printf '%s: %s and metadata identity\n' "$mode" "$result"
done
