#!/bin/sh
# An owned macOS client compiled against the native interface, run with both providers.
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -- "$here/../../.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/omnikit-sync-lifetime.XXXXXX")
trap 'rm -rf "$work"' EXIT
xcrun swiftc -O "$here/Lifetime.swift" -o "$work/client"
xcrun swiftc -O "$here/ConcurrentClient.swift" -o "$work/concurrent"
xcrun swiftc -module-name Synchronization -emit-library -enable-library-evolution \
    -enable-experimental-feature RawLayout -enable-experimental-feature StaticExclusiveOnly \
    "$root/Tweaks/Compatibility/Synchronization/Sources/Metadata.swift" \
    -o "$work/libswiftSynchronization.dylib"
"$work/client" > "$work/native.log" 2>&1
DYLD_PRINT_LIBRARIES=1 DYLD_LIBRARY_PATH="$work" "$work/client" > "$work/adapter.log" 2>&1
grep -q 'PASS: mutex releases stored object' "$work/native.log"
grep -q 'PASS: mutex releases stored object' "$work/adapter.log"
grep -Fq "$(cd "$work" && pwd -P)/libswiftSynchronization.dylib" "$work/adapter.log" || {
    cat "$work/adapter.log" >&2
    echo 'FAIL: adapter was not loaded' >&2
    exit 1
}
echo 'PASS: native and adapter providers release the fixture object'
"$work/concurrent" > "$work/concurrent-native.log" 2>&1
DYLD_PRINT_LIBRARIES=1 DYLD_LIBRARY_PATH="$work" "$work/concurrent" > "$work/concurrent-adapter.log" 2>&1
grep -q 'PASS: mutex concurrent counter 80000' "$work/concurrent-native.log"
grep -q 'PASS: mutex concurrent counter 80000' "$work/concurrent-adapter.log"
grep -Fq "$(cd "$work" && pwd -P)/libswiftSynchronization.dylib" "$work/concurrent-adapter.log" || {
    cat "$work/concurrent-adapter.log" >&2
    echo 'FAIL: concurrent client did not load adapter' >&2
    exit 1
}
echo 'PASS: native and adapter providers pass the mutex concurrency fixture'
