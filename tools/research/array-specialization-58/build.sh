#!/usr/bin/env bash
# Build the isolated AnyObject-specialization research dylib with the Swift 5.8
# Linux toolchain and the Theos iPhoneOS 16.5 SDK.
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
# interface is the compiler input for this file too.
python3 "$layout" "$interface" > "$work/Swift.swiftinterface"
compile -compile-module-from-interface "$work/Swift.swiftinterface" -parse-stdlib \
    -module-name Swift -o "$work/Swift.swiftmodule"

compile -parse-stdlib -parse-as-library -disable-objc-attr-requires-foundation-module \
    -enable-objc-interop -enable-library-evolution -swift-version 5 -O \
    -module-name Swift \
    -primary-file "$here/specializations.swift" "$work/Swift.swiftmodule" \
    -c -o "$work/specializations.o"

# Swift 5.8 marks some @_silgen_name definitions with private extern linkage,
# which ld64 refuses to export even when they are on the exported list. ld64
# cannot undo that bit, so clear it on the twelve symbols before linking.
python3 "$here/unhide.py" "$work/specializations.o" "$here/exports.txt"

name=libOmniKitArraySpec58.dylib
"$toolchain/bin/ld64.lld" -dylib -arch arm64 -platform_version ios 16.0 16.5 \
    -syslibroot "$sdk" -L"$sdk/usr/lib/swift" -lswiftCore -lswiftDarwin -lSystem \
    -install_name "@rpath/$name" -dead_strip \
    -exported_symbols_list "$here/exports.txt" \
    "$work/specializations.o" -o "$work/$name"
"$ldid" -S "$work/$name"
install -Dm755 "$work/$name" "$here/$name"
echo "$here/$name"
