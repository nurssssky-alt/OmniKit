#!/usr/bin/env bash
# Minimal insert image: metadata entry points + static storage class metadata,
# without the array bridge object, to keep Core imports small.
set -euo pipefail
t="$HOME/.cache/omnikit-theos"
sdk="$t/sdks/iPhoneOS16.5.sdk"
fw="$t/toolchain/linux/iphone"
out=${OUT:-/tmp/core-insert}
cat > "$out/exports.txt" <<'EOF'
_swift_conformsToProtocol2
_swift_getOpaqueTypeConformance2
_swift_getOpaqueTypeMetadata2
_swift_getTypeByMangledNameInContext2
_swift_getTypeByMangledNameInContextInMetadataState2
_$ss20__StaticArrayStorageCN
EOF
"$fw/bin/clang" -target arm64-apple-ios16.0 -isysroot "$sdk" -dynamiclib \
  -Wl,-install_name,/usr/lib/swift/libswiftCore.dylib \
  -Wl,-exported_symbols_list,"$out/exports.txt" \
  "$HOME/Vibecoded/OmniKit/Tweaks/Compatibility/SwiftCore/Metadata/SwiftMetadata.c" \
  "$out/storage.o" \
  -L"$sdk/usr/lib/swift" -lswiftCore -L"$sdk/usr/lib" -lSystem \
  -o "$out/libswiftCore-insert.dylib" 2>&1 | tail -3 || true
llvm-nm -um "$out/libswiftCore-insert.dylib" | sed 's/^.*external //' | head -20
