#!/usr/bin/env bash
# Build `/var/jb/tmp/np/libCore.dylib`, the libswiftCore carrier, with a real
# `String._validate<A: _UnicodeEncoding>(_:as:)` instead of its zero stub.
#
# The carrier re-exports the iPhoneOS 16.5 `libswiftCore.tbd` and adds zero
# data stubs for the symbols Claude imports that the 16.7 runtime does not
# export. `String._validate` is one of those symbols but is *called*, so it
# needs a real body (StringValidate.swift). Every other symbol keeps its zero
# stub, exactly as the carrier on the device had before.
#
# Usage: ./build.sh [--push]
#   --push  scp the built dylib to the iPad as /var/jb/tmp/np/libCore.dylib
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)

sdk="$HOME/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk"
toolchain="$HOME/.cache/omnikit-theos/toolchain/linux/iphone"
frontend="$toolchain/bin/swift-frontend"
ld64_lld="$HOME/.swiftpm/swift-sdks/darwin.artifactbundle/toolset/bin/orig/ld64.lld"
ldid="$HOME/.cache/omnikit-swift/linux/iphone/bin/ldid"
clang="$HOME/.cache/omnikit-theos/toolchain/linux/host/bin/clang"
interface="$sdk/usr/lib/swift/Swift.swiftmodule/arm64-apple-ios.swiftinterface"
layout="$here/../../../../Tweaks/Compatibility/SwiftCore/swift58_layout.py"
unhide="$here/../../array-specialization-58/unhide.py"
install_name="/var/jb/tmp/np/libCore.dylib"

if [[ $("$frontend" -version) != "Swift version 5.8 (swift-5.8-RELEASE)"* ]]; then
    echo 'Requires the Swift 5.8 release compiler' >&2
    exit 1
fi

work=$(mktemp -d)
trap 'rm -r "$work"' EXIT

# Swift 5.8's public interface omits non-public vtable slots. Same synthetic
# interface input the static array experiment uses.
python3 "$layout" "$interface" > "$work/Swift.swiftinterface"
"$frontend" -target arm64-apple-ios16.0 -sdk "$sdk" \
    -resource-dir "$toolchain/lib/swift" \
    -compile-module-from-interface "$work/Swift.swiftinterface" -parse-stdlib \
    -module-name Swift -o "$work/Swift.swiftmodule"

"$frontend" -target arm64-apple-ios16.0 -sdk "$sdk" \
    -resource-dir "$toolchain/lib/swift" \
    -parse-stdlib -parse-as-library -disable-objc-attr-requires-foundation-module \
    -enable-objc-interop -enable-library-evolution -swift-version 5 -O \
    -module-name Swift \
    -primary-file "$here/StringValidate.swift" "$work/Swift.swiftmodule" \
    -c -o "$work/StringValidate.o"

# Swift 5.8 marks @_silgen_name definitions with private extern linkage; ld64
# refuses to export them. Clear N_PEXT before linking.
validate='_$sSS9_validate_2asSSSgSRy8CodeUnitQzG_xmts16_UnicodeEncodingRzlFZ'
{ cat "$here/libCore-stubs.txt"; echo "$validate"; } > "$work/exports.txt"
python3 "$unhide" "$work/StringValidate.o" "$work/exports.txt"
install -Dm644 "$work/StringValidate.o" "$here/StringValidate.o"

# The zero stubs the carrier keeps, minus the _validate alias that this build
# replaces with the real function.
grep -v -F '_$sSS9_validate_2asSSSgSRy8CodeUnitQzG_xmts16_UnicodeEncodingRzlFZ' \
    "$here/libCore-stubs.txt" > "$work/stubs.txt"
{
    printf '/* auto-generated: libswiftCore carrier stubs, _validate excluded */\n'
    printf 'const unsigned long omnikit_core_stub_zero = 0;\n'
    while IFS= read -r sym; do
        [[ -z "$sym" || "$sym" == '_omnikit_core_stub_zero' ]] && continue
        printf '__asm__(".globl %s\\n.no_dead_strip %s\\n%s = _omnikit_core_stub_zero\\n");\n' \
            "$sym" "$sym" "$sym"
    done < "$work/stubs.txt"
} > "$work/libCore.c"

"$clang" -target arm64-apple-ios16.0 -isysroot "$sdk" -O2 -c \
    "$work/libCore.c" -o "$work/libCore.o"

"$ld64_lld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    "$work/libCore.o" "$work/StringValidate.o" -dylib \
    -install_name "$install_name" \
    -reexport_library "$sdk/usr/lib/swift/libswiftCore.tbd" \
    -exported_symbols_list "$work/exports.txt" \
    -L"$sdk/usr/lib" -lSystem -lobjc -o "$work/libCore.dylib"
"$ldid" -S "$work/libCore.dylib"
install -Dm755 "$work/libCore.dylib" "$here/libCore.dylib"

if [[ "${1:-}" == "--push" ]]; then
    scp -qO "$here/libCore.dylib" ipad:/var/jb/tmp/np/libCore.dylib
    ssh ipad 'chmod 755 /var/jb/tmp/np/libCore.dylib'
fi
echo "$here/libCore.dylib"
