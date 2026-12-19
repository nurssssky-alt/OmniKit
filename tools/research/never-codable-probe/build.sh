#!/usr/bin/env bash
# Build the isolated Never: Codable research dylib with the Swift 5.8 Linux
# toolchain and the Theos iPhoneOS 16.5 SDK.
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)

sdk="$HOME/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk"
toolchain="$HOME/.cache/omnikit-theos/toolchain/linux/iphone"
frontend="$toolchain/bin/swift-frontend"
ldid="$HOME/.cache/omnikit-swift/linux/iphone/bin/ldid"
interface="$sdk/usr/lib/swift/Swift.swiftmodule/arm64-apple-ios.swiftinterface"
layout="$here/../../../Tweaks/Compatibility/SwiftCore/swift58_layout.py"

if [[ $("$frontend" -version) != "Swift version 5.8 (swift-5.8-RELEASE)"* ]]; then
    echo 'Requires the Swift 5.8 release compiler' >&2
    exit 1
fi

work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
compile() {
    "$frontend" -target arm64-apple-ios16.0 -sdk "$sdk" \
        -resource-dir "$toolchain/lib/swift" "$@"
}

# The SDK's public interface omits non-public vtable slots, so the synthetic
# interface is the compiler input for this file too (same input
# array-specialization-58 uses).
python3 "$layout" "$interface" > "$work/Swift.swiftinterface"
compile -compile-module-from-interface "$work/Swift.swiftinterface" -parse-stdlib \
    -module-name Swift -o "$work/Swift.swiftmodule"

compile -parse-stdlib -parse-as-library -disable-objc-attr-requires-foundation-module \
    -enable-objc-interop -enable-library-evolution -swift-version 5 -O \
    -module-name Swift \
    -primary-file "$here/figure.swift" "$work/Swift.swiftmodule" \
    -c -o "$work/figure.o"

# The six Never symbols come out of this compilation with ordinary external
# linkage (n_type 0x0f, no N_PEXT), so the array-specialization's unhide.py is
# not needed here. Confirm that before linking, since ld64 refuses to export
# private-extern symbols.
if ! llvm-nm -gU "$work/figure.o" | grep -q '_\$ss5NeverOSEsWP'; then
    echo 'FAIL: compiled figure.o does not define $ss5NeverOSEsWP' >&2
    exit 1
fi

name=libOmniKitNeverCodable.dylib
"$toolchain/bin/ld64.lld" -dylib -arch arm64 -platform_version ios 16.0 16.5 \
    -syslibroot "$sdk" -L"$sdk/usr/lib/swift" -lswiftCore -lswiftDarwin -lSystem \
    -install_name "@rpath/$name" -dead_strip \
    -exported_symbols_list "$here/exports.txt" \
    "$work/figure.o" -o "$work/$name"
"$ldid" -S "$work/$name"
install -Dm755 "$work/$name" "$here/$name"
echo "$here/$name"
