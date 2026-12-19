#!/usr/bin/env bash
# Build libOmniKitRuntimeFunctions.dylib with the Theos Linux toolchain and the
# iPhoneOS 16.5 SDK.
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)

sdk=${SDK:-$HOME/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk}
toolchain=${THEOS:-$HOME/.cache/omnikit-theos}/toolchain/linux/iphone
ldid=${LDID:-$HOME/.cache/omnikit-swift/linux/iphone/bin/ldid}

for tool in "$toolchain/bin/clang" "$toolchain/bin/ld64.lld" "$ldid"; do
    [ -x "$tool" ] || { echo "FAIL: missing tool $tool" >&2; exit 1; }
done
[ -d "$sdk" ] || { echo "FAIL: missing SDK at $sdk" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -r "$work"' EXIT

"$toolchain/bin/clang" -target arm64-apple-ios16.0 -isysroot "$sdk" \
    -O2 -fPIC -Wall -Wextra -Werror -c "$here/runtime.c" -o "$work/runtime.o"

name=libOmniKitRuntimeFunctions.dylib
"$toolchain/bin/ld64.lld" -dylib -arch arm64 -platform_version ios 16.0 16.5 \
    -syslibroot "$sdk" -L"$sdk/usr/lib/swift" -lswiftCore -lSystem \
    -install_name "@rpath/$name" -dead_strip \
    -exported_symbols_list "$here/exports.txt" \
    "$work/runtime.o" -o "$work/$name"
"$ldid" -S "$work/$name"
install -Dm755 "$work/$name" "$here/$name"

# The dylib must export exactly the two new names.
exports=$(llvm-nm -gU "$here/$name" | awk '{print $3}' | sort)
expected=$(sort "$here/exports.txt")
if [ "$exports" != "$expected" ]; then
    echo "FAIL: unexpected export set" >&2
    printf 'actual:\n%s\nexpected:\n%s\n' "$exports" "$expected" >&2
    exit 1
fi
printf '%s\n' "$exports"
echo "$here/$name"
