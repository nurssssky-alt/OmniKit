#!/usr/bin/env bash
# Build `/var/jb/tmp/np/libSwiftUIc.dylib`, the SwiftUI path-rewrite carrier,
# with real Swift 5.8 bodies for the Swift 6 SwiftUI symbols Claude calls.
#
# The carrier re-exports the iPhoneOS 16.5 SwiftUI TBD and exports every one
# of the 627 missing SwiftUI symbols Claude imports.  A zero data alias is
# only a loader-level placeholder (a call into it raises SIGILL), so every
# symbol Claude is seen to execute gets a real body:
#
#   LazyState metadata accessor  Swift 5.8 struct  (LazyState.swift)
#   Bindable metadata accessor   Swift 5.8 struct  (Bindable.swift)
#
# Everything else keeps its zero stub from the original carrier.
#
# Usage: ./build-carrier.sh [--push]
#   --push  scp the built dylib to the iPad as /var/jb/tmp/np/libSwiftUIc.dylib
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)

sdk="$HOME/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk"
toolchain="$HOME/.cache/omnikit-theos/toolchain/linux/iphone"
frontend="$toolchain/bin/swift-frontend"
clang="$toolchain/bin/clang"
ld64_lld="$HOME/.swiftpm/swift-sdks/darwin.artifactbundle/toolset/bin/orig/ld64.lld"
ldid="$HOME/.cache/omnikit-swift/linux/iphone/bin/ldid"
localize="$here/../core-extras/localize.py"
install_name="/var/jb/tmp/np/libSwiftUIc.dylib"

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

# Module `SwiftUI`, Swift 5.8: the compiler emits the Swift 5.8 mangling for
# each generic struct, which is the Swift 6 symbol Claude calls
# (`$s7SwiftUI9LazyStateVMa`, `$s7SwiftUI8BindableVMa`).
real_exports=()
objects=()
for src in LazyState Bindable; do
    compile -parse-as-library -enable-library-evolution -swift-version 5 -O \
        -module-name SwiftUI -primary-file "$here/$src.swift" \
        -c -o "$work/$src.o"
    objects+=("$work/$src.o")
    # The leading "$" of the mangling is built with printf so the shell does
    # not interpret "$s" inside the expansion; the digit is the identifier
    # length prefix of the Swift mangling.
    real_exports+=("_$(printf '\044')s7SwiftUI$(printf '%s' "${#src}")${src}VMa")
done
# Protocol declarations: descriptors with the Swift 6 mangled names.
compile -parse-as-library -enable-library-evolution -swift-version 5 -O \
    -module-name SwiftUI -primary-file "$here/Protocols.swift" -c -o "$work/Protocols.o"
objects+=("$work/Protocols.o")
while IFS= read -r sym; do
    [[ -n "$sym" ]] && real_exports+=("$sym")
done < <(llvm-nm --defined-only "$work/Protocols.o" | awk '{print $3}' | grep '^_\$s7SwiftUI' | grep -E 'Mp$|TL$|PTl$')
printf '%s\n' "${real_exports[@]}" > "$work/real.txt"

# Clear N_PEXT on the listed exports and make every other definition local.
for obj in LazyState Bindable Protocols; do
    python3 "$localize" "$work/$obj.o" "$work/real.txt"
done

# The zero stubs that remain: every original carrier name without a real body.
grep -v -F -f "$work/real.txt" "$here/swiftui-stubs.txt" > "$work/stubs.txt"
{
    printf '/* auto-generated: SwiftUI carrier stubs without a real body */\n'
    while IFS= read -r sym; do
        [[ -z "$sym" || "$sym" == '_omnikit_swiftui_stub_zero' ]] && continue
        printf '__asm__(".globl %s\\n.no_dead_strip %s\\n%s = _omnikit_swiftui_stub_zero\\n");\n' \
            "$sym" "$sym" "$sym"
    done < "$work/stubs.txt"
    printf '__asm__(".globl _omnikit_swiftui_stub_zero\\n.no_dead_strip _omnikit_swiftui_stub_zero\\n'
    printf '.section __TEXT,__const\\n_omnikit_swiftui_stub_zero:\\n.quad 0\\n");\n'
} > "$work/swiftui.c"

"$clang" -target arm64-apple-ios16.0 -isysroot "$sdk" -O2 -c \
    "$work/swiftui.c" -o "$work/swiftui.o"

# The carrier's export set: the real bodies plus the remaining zero aliases.
# The shared zero slot itself is not exported, matching the original carrier.
{ cat "$work/real.txt"; grep -v '^_omnikit_swiftui_stub_zero$' "$work/stubs.txt"; } \
    > "$work/exports.txt"

"$ld64_lld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    "$work/swiftui.o" "${objects[@]}" -dylib \
    -install_name "$install_name" \
    -reexport_library "$sdk/System/Library/Frameworks/SwiftUI.framework/SwiftUI.tbd" \
    -reexport_library "$sdk/usr/lib/swift/libswiftCore.tbd" \
    -reexport_library "$sdk/usr/lib/swift/libswift_Concurrency.tbd" \
    -exported_symbols_list "$work/exports.txt" -dead_strip \
    -L"$sdk/usr/lib" -lSystem -lobjc \
    -o "$work/libSwiftUIc.dylib"
"$ldid" -S "$work/libSwiftUIc.dylib"
install -Dm755 "$work/libSwiftUIc.dylib" "$here/libSwiftUIc.dylib"

# The linked image must export every name in the list and nothing else.
actual=$(llvm-nm -gU "$here/libSwiftUIc.dylib" | awk '{print $3}' | sort)
expected=$(sort "$work/exports.txt")
if [ "$actual" != "$expected" ]; then
    echo "FAIL: export set differs from swiftui-stubs.txt" >&2
    diff <(printf '%s\n' "$expected") <(printf '%s\n' "$actual") >&2 || true
    exit 1
fi

if [[ "${1:-}" == "--push" ]]; then
    scp -qO "$here/libSwiftUIc.dylib" ipad:/var/jb/tmp/np/libSwiftUIc.dylib
    ssh ipad 'chmod 755 /var/jb/tmp/np/libSwiftUIc.dylib'
fi
echo "$here/libSwiftUIc.dylib"
