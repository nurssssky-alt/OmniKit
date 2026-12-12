#!/usr/bin/env bash
# Build the isolated arm64 test library with Theos' Swift 5.8 Linux toolchain.
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
destination=${1:?Usage: build-static-arrays.sh staging-directory}
sdk="$THEOS/sdks/iPhoneOS16.5.sdk"
toolchain="$THEOS/toolchain/linux/iphone"
frontend="$toolchain/bin/swift-frontend"
if [[ $("$frontend" -version) != "Swift version 5.8 (swift-5.8-RELEASE)"* ]]; then
    echo 'Static storage requires the Swift 5.8 release compiler' >&2
    exit 1
fi

work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
compile() {
    "$frontend" -target arm64-apple-ios16.0 -sdk "$sdk" \
        -resource-dir "$toolchain/lib/swift" "$@"
}

# Build just our additional primary file. Keep the synthetic interface out
# of the search paths of both the Foundation bridge and the SDK clients.
python3 "$here/swift58_layout.py" "$sdk/usr/lib/swift/Swift.swiftmodule/arm64-apple-ios.swiftinterface" \
    > "$work/Swift.swiftinterface"
compile -compile-module-from-interface "$work/Swift.swiftinterface" -parse-stdlib \
    -module-name Swift -o "$work/Swift.swiftmodule"
compile -parse-stdlib -parse-as-library -disable-objc-attr-requires-foundation-module \
    -enable-objc-interop -enable-library-evolution -swift-version 5 -O \
    -enable-experimental-concise-pound-file -module-name Swift \
    -primary-file "$here/StaticArrayStorage.swift" "$work/Swift.swiftmodule" -c -o "$work/storage.o"
compile -parse-as-library -O -module-name OmniKitArrayBridge \
    -c "$here/ArrayFoundationBridge.swift" -o "$work/bridge.o"

name=libOmniKitStaticArrays.dylib
"$toolchain/bin/ld64.lld" -dylib -arch arm64 -platform_version ios 16.0 16.5 \
    -syslibroot "$sdk" -L"$sdk/usr/lib/swift" -lswiftCore -lswiftDarwin -lSystem -lobjc \
    -framework Foundation -lswiftFoundation -lswiftDispatch -lswiftObjectiveC -lswiftCoreFoundation \
    -install_name "@rpath/$name" -dead_strip -exported_symbols_list "$here/exports.txt" \
    "$work/storage.o" "$work/bridge.o" -o "$work/$name"
"$toolchain/bin/ldid" -S "$work/$name"
install -Dm755 "$work/$name" "$destination/$name"
