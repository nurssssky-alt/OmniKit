#!/bin/bash
# Keep SDK client compilation independent from the OmniKit module search path.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${1:?Usage: build-sdk-clients.sh output-directory}
mkdir -p "$out"
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
case "$(xcrun --sdk iphoneos --show-sdk-version)" in
    18.*) ;;
    *) echo "Select Xcode with an iOS 18 SDK" >&2; exit 1 ;;
esac
xcrun swiftc --version
xcrun --sdk iphoneos --show-sdk-version
compile_client() {
    local source=$1 name=$2
    xcrun swiftc -sdk "$sdk" -target arm64-apple-ios18.0 -O -module-name "$name" \
        -emit-object "$source" -o "$out/$name.o"
    xcrun vtool -show-build "$out/$name.o" > "$out/$name.platform"
    grep -q 'platform IOS' "$out/$name.platform"
    grep -q 'minos 18.0' "$out/$name.platform"
    xcrun nm -uj "$out/$name.o" | LC_ALL=C sort -u > "$out/$name.imports"
}

compile_client "$here/effects.swift" effects
compile_client "$here/transition.swift" transition
compile_client "$here/../static-array-probe/materializing-cases.swift" arrays
export LC_ALL=C
awk '/^_\$s7Symbols/ { print }' "$here/expected-symbols.txt" "$here/claude.txt" "$here/claude-widget.txt" \
    | sort -u > "$out/required.txt"
comm -23 "$out/required.txt" "$out/effects.imports" > "$out/missing.txt"
if [ -s "$out/missing.txt" ]; then
    echo "Expected imports missing from the SDK client" >&2
    cat "$out/missing.txt" >&2
    exit 1
fi
grep -F '_$s7SwiftUI17ContentTransitionV12symbolEffect_' "$out/transition.imports"
grep -F '_$ss20__StaticArrayStorageCN' "$out/arrays.imports"

# Record the same public behavior on Apple's native implementation.
xcrun swiftc -O -target arm64-apple-macos15.0 "$here/effects.swift" -o "$out/native"
"$out/native" | tee "$out/native.txt"

# Use an installed iOS 18 simulator when available on the runner.
device=$(xcrun simctl list devices available --json | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
print(next((d["udid"] for runtime in sorted(devices, reverse=True)
            if ".iOS-18-" in runtime for d in devices[runtime]
            if d["name"].startswith("iPhone")), ""))
')
if [ -n "$device" ]; then
    xcrun swiftc -O -target arm64-apple-ios18.0-simulator -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
        "$here/effects.swift" -o "$out/effects-sim"
    xcrun simctl bootstatus "$device" -b
    xcrun simctl spawn "$device" "$out/effects-sim" > "$out/simulator.txt"
    diff -u "$out/native.txt" "$out/simulator.txt"
    echo "PASS: native iOS 18 and macOS results agree"
else
    echo "No iOS 18 simulator available. Recorded the native macOS reference."
fi
