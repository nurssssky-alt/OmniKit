#!/bin/sh
# Build the research-only SwiftUI identity carrier for arm64 iOS.
#
# Output: OUT/libSwiftUI-carrier.dylib (default OUT=/tmp/omnikit-ordinal-patch)
#
# The image has system SwiftUI's install name and re-exports the SDK's
# SwiftUI stub, so an inserted image shares the identity a Claude import
# already names. One extra export, the missing CoordinateSpaceProtocol
# metadata symbol, is a zero data stub. See README.md for the probe.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
out=${OUT:-/tmp/omnikit-ordinal-patch}
sdk=${SDK:-$HOME/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk}
theos_bin=${THEOS_BIN:-$HOME/.cache/omnikit-theos/toolchain/linux/iphone/bin}
host_bin=${HOST_BIN:-$HOME/.cache/omnikit-theos/toolchain/linux/host/bin}
ld64_lld=${LD64_LLD:-$HOME/.swiftpm/swift-sdks/darwin.artifactbundle/toolset/bin/orig/ld64.lld}
clang=${CC:-$host_bin/clang}
sign=${LDID:-$theos_bin/ldid}

mkdir -p "$out"
"$clang" -target arm64-apple-ios16.0 -isysroot "$sdk" -O2 -c "$here/carrier.c" \
    -o "$out/swiftui-carrier.o"
"$ld64_lld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    "$out/swiftui-carrier.o" -dylib \
    -install_name /System/Library/Frameworks/SwiftUI.framework/SwiftUI \
    -reexport_library "$sdk/System/Library/Frameworks/SwiftUI.framework/SwiftUI.tbd" \
    -L"$sdk/usr/lib" -lSystem -lobjc \
    -o "$out/libSwiftUI-carrier.dylib" 2>/dev/null
"$sign" -S "$out/libSwiftUI-carrier.dylib"
echo "built $out/libSwiftUI-carrier.dylib"
