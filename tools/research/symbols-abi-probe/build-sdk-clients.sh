#!/bin/bash
# Keep SDK client compilation independent from the OmniKit module search path.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${1:?Usage: build-sdk-clients.sh output-directory}
mkdir -p "$out"
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
sdk_version=$(xcrun --sdk iphoneos --show-sdk-version)
if [ "$sdk_version" != 18.5 ]; then
    echo "Select the iOS 18.5 SDK used by the provider checks" >&2
    exit 1
fi
xcrun swiftc --version
echo "iOS SDK $sdk_version"
check_build() {
    xcrun vtool -show-build "$1" | tee "$1.platform"
    awk -v minimum="$2" -v sdk="$sdk_version" '
        $1=="platform" && $2=="IOS" {platform=1}
        $1=="minos" && $2==minimum {target=1}
        $1=="sdk" && $2==sdk {version=1}
        END {exit !(platform && target && version)}
    ' "$1.platform"
}
compile_client() {
    local source=$1 name=$2 minimum=$3
    shift 3
    xcrun --sdk iphoneos swiftc -sdk "$sdk" -target "arm64-apple-ios$minimum" -O -module-name "$name" \
        -emit-object "$source" "$@" -o "$out/$name.o"
    check_build "$out/$name.o" "$minimum"
    xcrun nm -uj "$out/$name.o" | LC_ALL=C sort -u > "$out/$name.imports"
}

compile_client "$here/effects.swift" effects 18.0
compile_client "$here/transition.swift" transition 18.0
compile_client "$here/../static-array-probe/storage-stress.swift" stress 18.0
compile_client "$here/variable-color-contract.swift" combined 18.0 -DCOMBINED
export LC_ALL=C

# Preserve the actual Apple-linked controls alongside the objects used on Linux.
# Keep the 18.0 object identical between the system and compatibility links.
for major in 16 17 18; do
    name=arrays$major
    if [ "$major" = 18 ]; then name=arrays; fi
    compile_client "$here/../static-array-probe/materializing-cases.swift" "$name" "$major.0"
    # The Swift driver invokes clang for the final link. Without SDKROOT it
    # may select the host macOS SDK even when the object targets iOS.
    SDKROOT="$sdk" xcrun --sdk iphoneos swiftc -sdk "$sdk" -target "arm64-apple-ios$major.0" \
        "$out/$name.o" -o "$out/$name.system"
    check_build "$out/$name.system" "$major.0"
    xcrun nm -m -u "$out/$name.system" > "$out/$name.system-bindings"
    grep -E '(StaticArrayStorageCN|swift_getTypeByMangledNameInContext2?) .*libswiftCore' \
        "$out/$name.system-bindings"
done
grep -Fx '_swift_getTypeByMangledNameInContext' "$out/arrays16.imports"
grep -Fx '_swift_getTypeByMangledNameInContext2' "$out/arrays17.imports"
if grep -Fq '_$ss20__StaticArrayStorageCN' "$out/arrays16.imports" "$out/arrays17.imports"; then
    echo 'Unexpected static array metadata before iOS 18' >&2
    exit 1
fi
grep -F '_$sSa10FoundationE34_conditionallyBridgeFromObjectiveC_' "$out/stress.imports"
grep -F '_$sSa10FoundationE36_unconditionallyBridgeFromObjectiveC' "$out/stress.imports"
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
        SDKROOT="$simulator_sdk" xcrun --sdk iphonesimulator swiftc -O \
            -target arm64-apple-ios18.0-simulator -sdk "$simulator_sdk" \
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
