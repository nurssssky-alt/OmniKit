#!/usr/bin/env bash
# Build the C device verifier for the runtime-function library, link it against
# libOmniKitRuntimeFunctions.dylib, sign, and run it on iPadOS 16.7 as mobile.
#
# Usage: test-device.sh [ssh-host]      (default: ipad)
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
theos=${THEOS:-$HOME/.cache/omnikit-theos}
sdk=${SDK:-$theos/sdks/iPhoneOS16.5.sdk}
tc=${TC:-$theos/toolchain/linux/iphone}
ldid=${LDID:-$HOME/.cache/omnikit-swift/linux/iphone/bin/ldid}
out=${OUT:-/tmp/omnikit-runtime-functions}
remote=/var/jb/tmp/omnikit-runtime-functions
export LC_ALL=C

if [ ! -d "$sdk" ]; then
    echo "FAIL: missing SDK at $sdk" >&2
    exit 1
fi
for tool in "$tc/bin/clang" "$tc/bin/swift-frontend" "$tc/bin/ld64.lld" "$ldid"; do
    [ -x "$tool" ] || { echo "FAIL: missing tool $tool" >&2; exit 1; }
done

dylib="$here/libOmniKitRuntimeFunctions.dylib"
newstub="$here/sdk-stub/usr/lib/swift/libswiftCore.tbd"
[ -f "$dylib" ] || { echo "FAIL: run ./build.sh first ($dylib missing)" >&2; exit 1; }
[ -f "$newstub" ] || { echo "FAIL: missing augmented stub $newstub" >&2; exit 1; }

mkdir -p "$out"

# 1. The Swift error type object: type metadata and Error conformance witness.
"$tc/bin/swift-frontend" -target arm64-apple-ios16.0 -sdk "$sdk" \
    -resource-dir "$tc/lib/swift" -parse-as-library -enable-library-evolution \
    -module-name RfErr -O -c "$here/errtype.swift" -o "$out/errtype.o"
llvm-nm -gU "$out/errtype.o" | awk '/\$s5RfErr1EON|\$s5RfErr1EOs5ErrorAAMc/ {print}'

# 2. Compile and link the client. The dylib is a positional input before the
#    augmented libswiftCore stub, so both new names bind to it.
"$tc/bin/clang" -target arm64-apple-ios16.0 -isysroot "$sdk" -O1 -c \
    "$here/test-client.c" -o "$out/client.o"

"$tc/bin/ld64.lld" -arch arm64 -platform_version ios 16.0 16.5 \
    -syslibroot "$sdk" -L"$sdk/usr/lib/swift" -ignore_auto_link \
    "$out/client.o" "$out/errtype.o" "$dylib" "$newstub" \
    -lswiftCore -lSystem -lobjc -rpath @executable_path \
    -o "$out/client"

# 3. The two imports must resolve to the library, not to libswiftCore.
llvm-nm -m -u "$out/client" > "$out/client.bindings"
if ! grep -q '(from libOmniKitRuntimeFunctions)' "$out/client.bindings"; then
    echo "FAIL: client does not import libOmniKitRuntimeFunctions" >&2
    cat "$out/client.bindings" >&2
    exit 1
fi
grep -E 'libOmniKitRuntimeFunctions' "$out/client.bindings"

# 4. Sign both images, then run as mobile with the dylib on the loader path.
"$ldid" -S "$out/client"
"$ldid" -S "$dylib"

if ! ssh -o BatchMode=yes -o ConnectTimeout=4 "$host" true >/dev/null 2>&1; then
    echo "NOT RUN: $host is not reachable over ssh"
    exit 0
fi

ssh "$host" "mkdir -p $remote"
scp -O "$out/client" "$dylib" "$host:$remote/"
ssh "$host" "chmod 755 $remote/client $remote/libOmniKitRuntimeFunctions.dylib"

result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'LD_LIBRARY_PATH=$remote $remote/client'" 2>&1 || true)
case "$result" in
    *'PASS: runtime function probes behave'*) ;;
    *)
        printf '%s\n' "$result" >&2
        echo 'FAIL: client did not pass on device' >&2
        exit 1
        ;;
esac
printf '%s\n' "$result"
