#!/usr/bin/env bash
# Build the two owned runtime comparisons with the same packaged library as the SDK clients.
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
sdk=${SDK:-${THEOS:?Set THEOS}/sdks/iPhoneOS16.5.sdk}
toolchain="${THEOS:?Set THEOS}/toolchain/linux/iphone"
metadata=${1:?Usage: link-packaged.sh libOmniKitSwiftMetadata.dylib output-directory}
destination=${2:?Missing output directory}
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
common=(-arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk"
        -L"$sdk/usr/lib/swift" -ignore_auto_link -lswiftCore -lSystem)

"$toolchain/bin/swift-frontend" -target arm64-apple-ios16.0 -sdk "$sdk" \
    -resource-dir "$toolchain/lib/swift" -parse-as-library -enable-library-evolution \
    -module-name OpaqueProbe -O -c "$here/OpaqueProvider.swift" -o "$work/opaque.o"
ld64.lld -dylib "${common[@]}" -lobjc -install_name @rpath/libOpaqueProbe.dylib \
    "$work/opaque.o" -o "$work/libOpaqueProbe.dylib"
ldid -S "$work/libOpaqueProbe.dylib"

link_test() {
    local source=$1 name=$2
    clang -Wall -Wextra -Werror -target arm64-apple-ios16.0 -isysroot "$sdk" \
        -DOMNIKIT_PACKAGED_METADATA -c "$here/$source" -o "$work/$name.o"
    ld64.lld "${common[@]}" "$metadata" -rpath @executable_path \
        "$work/$name.o" -o "$work/$name"
    ldid -S "$work/$name"
    llvm-nm -m -u "$work/$name" >> "$work/bindings"
}
link_test client.c context-lookup
link_test OpaqueMetadata.c opaque-lookup

# Fail at build time if a function under test disappears or changes provider.
manifest="$here/../../../Tweaks/Compatibility/SwiftCore/Metadata/exports.txt"
awk '/\(undefined\) external .* \(from libOmniKitSwiftMetadata\)/ {print $3}' \
    "$work/bindings" | sort -u > "$work/packaged"
diff -u "$manifest" "$work/packaged"
sed 's/2$//' "$manifest" > "$work/original"
awk '/\(undefined\) external .* \(from libswiftCore\)/ {print $3}' \
    "$work/bindings" | sort -u > "$work/native"
diff -u "$work/original" "$work/native"
mkdir -p "$destination"
cp "$work/context-lookup" "$work/opaque-lookup" "$work/libOpaqueProbe.dylib" "$destination/"
echo 'PASS: all five metadata pairs have separate system and packaged providers'
