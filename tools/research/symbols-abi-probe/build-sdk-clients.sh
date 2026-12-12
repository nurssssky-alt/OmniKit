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
grep -F '_$s7Symbols19ReplaceSymbolEffectV5magic8fallback' "$out/effects.imports"
grep -F '_$s7SwiftUI17ContentTransitionV12symbolEffect_' "$out/transition.imports"
grep -F '_$ss20__StaticArrayStorageCN' "$out/arrays.imports"

# Record the same public behavior on Apple's native implementation.
xcrun swiftc -O -target arm64-apple-macos15.0 "$here/effects.swift" -o "$out/native"
"$out/native" | tee "$out/native.txt"
