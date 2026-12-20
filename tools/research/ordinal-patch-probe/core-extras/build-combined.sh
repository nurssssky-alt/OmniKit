#!/usr/bin/env bash
# Build `/var/jb/tmp/np/libCore.dylib`, the libswiftCore carrier, with real
# implementations for every symbol Claude actually calls at runtime.
#
# The carrier re-exports the iPhoneOS 16.5 `libswiftCore.tbd` and adds the
# symbols Claude imports that the 16.7 runtime does not export. A zero data
# stub is only a loader-level placeholder (a call into it raises SIGILL), so
# every entry point Claude executes gets a real body:
#
#   String._validate          Swift 5.8 body     (StringValidate.swift)
#   Array AnyObject (12)      Swift 5.8 bodies   (array-specialization-58)
#   Never witness tables (2)  Swift 5.8 bodies   (never-codable-probe)
#   __StaticArrayStorageCN    Swift 5.8 class    (StaticArrayStorage.swift)
#   metadata 5 entry points   C forwards         (core-runtime.c)
#   runtime functions (2)     C forwards         (core-runtime.c)
#
# Everything else (RangeSet, UTF8Span, `_swift_coroFrameAlloc`,
# `_swift_runtimeSupportsNoncopyableTypes`) keeps its zero stub: Claude does
# not call those yet.
#
# Usage: ./build-combined.sh [--push]
#   --push  scp the built dylib to the iPad as /var/jb/tmp/np/libCore.dylib
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)

sdk="$HOME/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk"
toolchain="$HOME/.cache/omnikit-theos/toolchain/linux/iphone"
frontend="$toolchain/bin/swift-frontend"
clang="$toolchain/bin/clang"
ld64_lld="$HOME/.swiftpm/swift-sdks/darwin.artifactbundle/toolset/bin/orig/ld64.lld"
ldid="$HOME/.cache/omnikit-swift/linux/iphone/bin/ldid"
interface="$sdk/usr/lib/swift/Swift.swiftmodule/arm64-apple-ios.swiftinterface"
layout="$here/../../../../Tweaks/Compatibility/SwiftCore/swift58_layout.py"
static_arrays="$here/../../../../Tweaks/Compatibility/SwiftCore/StaticArrayStorage.swift"
array_spec="$here/../../array-specialization-58/specializations.swift"
never_codable="$here/../../never-codable-probe/figure.swift"
install_name="/var/jb/tmp/np/libCore.dylib"

for tool in "$frontend" "$clang" "$ld64_lld" "$ldid"; do
    [[ -x "$tool" ]] || { echo "FAIL: missing tool $tool" >&2; exit 1; }
done
[[ -d "$sdk" ]] || { echo "FAIL: missing SDK $sdk" >&2; exit 1; }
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

# Swift 5.8's public interface omits non-public vtable slots. Same synthetic
# interface input the static array, array-specialization and never-codable
# experiments use.
python3 "$layout" "$interface" > "$work/Swift.swiftinterface"
compile -compile-module-from-interface "$work/Swift.swiftinterface" -parse-stdlib \
    -module-name Swift -o "$work/Swift.swiftmodule"
compile -parse-stdlib -parse-as-library -disable-objc-attr-requires-foundation-module \
    -enable-objc-interop -enable-library-evolution -swift-version 5 -O \
    -enable-experimental-concise-pound-file -module-name Swift \
    -primary-file "$here/StringValidate.swift" "$work/Swift.swiftmodule" \
    -c -o "$work/StringValidate.o"
compile -parse-stdlib -parse-as-library -disable-objc-attr-requires-foundation-module \
    -enable-objc-interop -enable-library-evolution -swift-version 5 -O \
    -enable-experimental-concise-pound-file -module-name Swift \
    -primary-file "$array_spec" "$work/Swift.swiftmodule" \
    -c -o "$work/specializations.o"
compile -parse-stdlib -parse-as-library -disable-objc-attr-requires-foundation-module \
    -enable-objc-interop -enable-library-evolution -swift-version 5 -O \
    -enable-experimental-concise-pound-file -module-name Swift \
    -primary-file "$never_codable" "$work/Swift.swiftmodule" \
    -c -o "$work/figure.o"
compile -parse-stdlib -parse-as-library -disable-objc-attr-requires-foundation-module \
    -enable-objc-interop -enable-library-evolution -swift-version 5 -O \
    -enable-experimental-concise-pound-file -module-name Swift \
    -primary-file "$static_arrays" "$work/Swift.swiftmodule" \
    -c -o "$work/storage.o"

# Every symbol that gets a real body in this build. These are the entries
# `auto-carriers.py` wrote as zero aliases in `libCore-stubs.txt` that the
# combined carrier now implements.
real_exports=(
    '_$ss20__StaticArrayStorageCN'
    '_$ss5NeverOSEsWP'
    '_$ss5NeverOSesWP'
    '_swift_conformsToProtocol2'
    '_swift_getExtendedFunctionTypeMetadata'
    '_swift_getOpaqueTypeConformance2'
    '_swift_getOpaqueTypeMetadata2'
    '_swift_getTypeByMangledNameInContext2'
    '_swift_getTypeByMangledNameInContextInMetadataState2'
    '_swift_willThrowTypedImpl'
    '_$sSS9_validate_2asSSSgSRy8CodeUnitQzG_xmts16_UnicodeEncodingRzlFZ'
    '_$sSa034_makeUniqueAndReserveCapacityIfNotB0yyFyXl_Ts5'
    '_$sSa16_createNewBuffer14bufferIsUnique15minimumCapacity13growForAppendySb_SiSbtFyXl_Ts5'
    '_$sSa37_appendElementAssumeUniqueAndCapacity_03newB0ySi_xntFyXl_Ts5'
    '_$ss12_ArrayBufferV13_copyContents12initializings16IndexingIteratorVyAByxGG_SitSryxG_tFyXl_Ts5'
    '_$ss12_ArrayBufferV19_getElementSlowPathyyXlSiFyXl_Ts5'
    '_$ss12_ArrayBufferV20_consumeAndCreateNew14bufferIsUnique15minimumCapacity13growForAppendAByxGSb_SiSbtFyXl_Ts5'
    '_$ss15ContiguousArrayV034_makeUniqueAndReserveCapacityIfNotD0yyFyXl_Ts5'
    '_$ss15ContiguousArrayV12_endMutationyyFyXl_Ts5'
    '_$ss15ContiguousArrayV15reserveCapacityyySiFyXl_Ts5'
    '_$ss15ContiguousArrayV36_reserveCapacityAssumingUniqueBuffer8oldCountySi_tFyXl_Ts5'
    '_$ss15ContiguousArrayV37_appendElementAssumeUniqueAndCapacity_03newD0ySi_xntFyXl_Ts5'
    '_$ss22_ContiguousArrayBufferV20_consumeAndCreateNew14bufferIsUnique15minimumCapacity13growForAppendAByxGSb_SiSbtFyXl_Ts5'
)
printf '%s\n' "${real_exports[@]}" > "$work/real.txt"

# Swift 5.8 marks `@_silgen_name` definitions private-extern, which ld64
# refuses to export even when listed, and the primary-file objects also carry
# extra global definitions (stdlib copies, `_symbolic*`, reflection version)
# that collide when the four objects are linked into one dylib. Clear the
# N_PEXT bit on the listed exports and make every other definition local.
for obj in StringValidate specializations figure storage; do
    python3 "$here/localize.py" "$work/$obj.o" "$work/real.txt"
done

# The zero stubs that remain: every name in libCore-stubs.txt that does not
# now have a real body. `_omnikit_core_stub_zero` is the shared zero slot.
grep -v -F -f "$work/real.txt" "$here/libCore-stubs.txt" > "$work/stubs.txt"
{
    printf '/* auto-generated: libswiftCore carrier stubs without a real body */\n'
    printf 'const unsigned long omnikit_core_stub_zero = 0;\n'
    while IFS= read -r sym; do
        [[ -z "$sym" || "$sym" == '_omnikit_core_stub_zero' ]] && continue
        printf '__asm__(".globl %s\\n.no_dead_strip %s\\n%s = _omnikit_core_stub_zero\\n");\n' \
            "$sym" "$sym" "$sym"
    done < "$work/stubs.txt"
} > "$work/libCore.c"

"$clang" -target arm64-apple-ios16.0 -isysroot "$sdk" -O2 -c \
    "$work/libCore.c" -o "$work/libCore.o"
"$clang" -target arm64-apple-ios16.0 -isysroot "$sdk" -O2 -fPIC \
    -Wall -Wextra -Werror -c "$here/core-runtime.c" -o "$work/core-runtime.o"

# The carrier's export set: the real bodies plus the remaining zero aliases
# plus the shared zero slot.
{ cat "$work/real.txt"; cat "$work/stubs.txt"; } > "$work/exports.txt"

# Link the carrier: the real bodies, the remaining zero aliases, and the shared
# zero slot, re-exporting the 16.5 libswiftCore stub.
"$ld64_lld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    "$work/libCore.o" "$work/core-runtime.o" "$work/StringValidate.o" \
    "$work/specializations.o" "$work/figure.o" "$work/storage.o" -dylib \
    -install_name "$install_name" \
    -reexport_library "$sdk/usr/lib/swift/libswiftCore.tbd" \
    -exported_symbols_list "$work/exports.txt" -dead_strip \
    -L"$sdk/usr/lib" -lSystem -lobjc \
    -o "$work/libCore.dylib"
"$ldid" -S "$work/libCore.dylib"
install -Dm755 "$work/libCore.dylib" "$here/libCore.dylib"

# The linked image must export every name in the list and nothing else.
actual=$(llvm-nm -gU "$here/libCore.dylib" | awk '{print $3}' | sort)
expected=$(sort "$work/exports.txt")
if [ "$actual" != "$expected" ]; then
    echo "FAIL: export set differs from libCore-stubs.txt" >&2
    diff <(printf '%s\n' "$expected") <(printf '%s\n' "$actual") >&2 || true
    exit 1
fi

if [[ "${1:-}" == "--push" ]]; then
    scp -qO "$here/libCore.dylib" ipad:/var/jb/tmp/np/libCore.dylib
    ssh ipad 'chmod 755 /var/jb/tmp/np/libCore.dylib'
fi
echo "$here/libCore.dylib"
