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
    shift 2
    xcrun swiftc -sdk "$sdk" -target arm64-apple-ios18.0 -O -module-name "$name" \
        -emit-object "$source" "$@" -o "$out/$name.o"
    xcrun vtool -show-build "$out/$name.o" > "$out/$name.platform"
    grep -q 'platform IOS' "$out/$name.platform"
    grep -q 'minos 18.0' "$out/$name.platform"
    xcrun nm -uj "$out/$name.o" | LC_ALL=C sort -u > "$out/$name.imports"
}

compile_client "$here/effects.swift" effects
compile_client "$here/transition.swift" transition
compile_client "$here/../static-array-probe/materializing-cases.swift" arrays
compile_client "$here/../static-array-probe/storage-stress.swift" stress
compile_client "$here/variable-color-contract.swift" combined -DCOMBINED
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
for client in arrays stress combined; do
    grep -Fx '_$ss20__StaticArrayStorageCN' "$out/$client.imports"
    grep -Fx '_$sSa10FoundationE19_bridgeToObjectiveCSo7NSArrayCyF' "$out/$client.imports"
done
grep -F '_$s7SwiftUI17ContentTransitionV12symbolEffect_' "$out/combined.imports"
grep -F '_$s7Symbols25VariableColorSymbolEffect' "$out/combined.imports"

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
    xcrun simctl bootstatus "$device" -b
    simulator_sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
    simulate() {
        xcrun swiftc -O -target arm64-apple-ios18.0-simulator -sdk "$simulator_sdk" \
            "$1" -o "$out/client-sim"
        xcrun simctl spawn "$device" "$out/client-sim"
    }
    simulate "$here/effects.swift" > "$out/simulator.txt"
    diff -u "$out/native.txt" "$out/simulator.txt"
    echo "PASS: native iOS 18 and macOS results agree"
    simulate "$here/../static-array-probe/materializing-cases.swift"
    simulate "$here/../static-array-probe/storage-stress.swift"
else
    echo "No iOS 18 simulator available. Recorded the native macOS reference."
fi
