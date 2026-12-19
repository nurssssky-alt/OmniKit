#!/bin/sh
# Build the Swift 5.8 `Never: Codable` client with the Linux toolchain and the
# Theos iPhoneOS 16.5 SDK, bind its two `Never` witness-table imports to
# libOmniKitNeverCodable.dylib, run it on iPadOS 16.7.16 as mobile and check
# the runtime assertions.
#
# Usage: test-device.sh [ssh-host]      (default: ipad)
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
theos=${THEOS:-$HOME/.cache/omnikit-theos}
sdk=${SDK:-$theos/sdks/iPhoneOS16.5.sdk}
tc=${TC:-$theos/toolchain/linux/iphone}
lldid=${LDID:-$HOME/.cache/omnikit-swift/linux/iphone/bin/ldid}
out=${OUT:-/tmp/omnikit-never-codable}
remote=/var/jb/tmp/omnikit-never-codable
# The split Swift 5.8 compiler needs its host libraries while running.
hostlibs=${HOST_LIBS:-$HOME/.cache/omnikit-swift/lib}
if [ -d "$hostlibs" ]; then
    LD_LIBRARY_PATH=$hostlibs${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
    export LD_LIBRARY_PATH
fi
export LC_ALL=C

if [ ! -d "$sdk" ]; then
    echo "FAIL: missing SDK at $sdk" >&2
    exit 1
fi
for tool in "$tc/bin/swift-frontend" "$tc/bin/ld64.lld" "$lldid"; do
    [ -x "$tool" ] || { echo "FAIL: missing tool $tool" >&2; exit 1; }
done

dylib="$here/libOmniKitNeverCodable.dylib"
newstub="$here/sdk-stub/usr/lib/swift/libswiftCore.tbd"
[ -f "$dylib" ] || { echo "FAIL: run ./build.sh first ($dylib missing)" >&2; exit 1; }
[ -f "$newstub" ] || { echo "FAIL: missing augmented stub $newstub" >&2; exit 1; }

mkdir -p "$out/patch/Swift.swiftmodule" "$out/module-cache"

# 1. The client names `Never` as a Codable argument, which needs the
#    `Never: Encodable`/`Never: Decodable` conformances the SDK interface
#    lacks. A private copy of the interface with the two conformances added
#    is the compiler input; the SDK itself is untouched. The interfaces are
#    the only thing the overlay carries: `arm64-apple-ios.swiftinterface` is
#    the source of truth Swift 5.8 resolves the witness tables from.
python3 "$here/never_codable_interface.py" \
    "$sdk/usr/lib/swift/Swift.swiftmodule/arm64-apple-ios.swiftinterface" \
    "$out/patch/Swift.swiftmodule/arm64-apple-ios.swiftinterface"
"$tc/bin/swift-frontend" -frontend -c \
    -primary-file "$here/test-client.swift" \
    -target arm64-apple-ios16.0 -enable-objc-interop -sdk "$sdk" \
    -swift-version 5 -O -resource-dir "$tc/lib/swift" \
    -I "$out/patch" -module-cache-path "$out/module-cache" \
    -module-name NeverCodableClient -enable-default-cmo \
    -o "$out/client.o"

# 2. The client must reference both witness tables.
nm=${NM:-llvm-nm}
check_references() {
    nm_undef=$($nm -um "$1")
    referenced=$(printf '%s\n' "$nm_undef" | grep -c '_\$ss5NeverOSEsWP\|_\$ss5NeverOSesWP' || true)
    [ "$referenced" -ge 2 ] || {
        echo "FAIL: $1 references $referenced Never witness tables, expected 2" >&2
        printf '%s\n' "$nm_undef" >&2
        exit 1
    }
    echo "$1 references $referenced of 2 Never witness tables"
    printf '%s\n' "$nm_undef" | grep '_\$ss5NeverOSEsWP\|_\$ss5NeverOSesWP'
}
check_references "$out/client.o"

# 3. Link. The dylib is a positional input before the augmented libswiftCore
#    stub, so the two witness-table imports resolve to libOmniKitNeverCodable
#    and the client records it as a dependency. `-ignore_auto_link` keeps the
#    SDK's own libswiftCore stub from re-adding the unsupported names.
"$tc/bin/ld64.lld" -arch arm64 -platform_version ios 16.0 16.5 \
    -syslibroot "$sdk" -L"$sdk/usr/lib/swift" -ignore_auto_link \
    "$out/client.o" "$dylib" "$newstub" \
    -lswiftCore -lSystem -lobjc -rpath @executable_path \
    -o "$out/client"
check_references "$out/client"

# 4. The client's bind table must name the dylib for every witness it imports.
objdump=${OBJDUMP:-llvm-objdump}
bound=$($objdump --macho --bind "$out/client" 2>/dev/null |
    grep -c 'libOmniKitNeverCodable _\$ss5NeverOSEsWP\|libOmniKitNeverCodable _\$ss5NeverOSesWP' || true)
[ "$bound" -ge 2 ] || {
    echo "FAIL: $bound Never witness imports bind to libOmniKitNeverCodable, expected 2" >&2
    $objdump --macho --bind "$out/client" 2>/dev/null | grep 'NeverOSEsWP\|NeverOSesWP' >&2 || true
    exit 1
}
echo "Bound $bound of 2 Never witness imports to libOmniKitNeverCodable"
$objdump --macho --bind "$out/client" 2>/dev/null | grep 'libOmniKitNeverCodable' || true

# 5. Sign both images, then run as mobile with the dylib on the loader path.
"$lldid" -S "$out/client"
"$lldid" -S "$dylib"

if ! ssh -o BatchMode=yes -o ConnectTimeout=4 "$host" true >/dev/null 2>&1; then
    echo "NOT RUN: $host is not reachable over ssh"
    exit 0
fi

ssh "$host" "mkdir -p $remote"
scp -O "$out/client" "$dylib" "$host:$remote/"
ssh "$host" "chmod 755 $remote/client $remote/libOmniKitNeverCodable.dylib"

result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'LD_LIBRARY_PATH=$remote $remote/client'" 2>&1 || true)
case "$result" in
    *'PASS: Never Codable witnesses behave'*) ;;
    *)
        printf '%s\n' "$result" >&2
        echo 'FAIL: client did not pass on device' >&2
        exit 1
        ;;
esac
printf '%s\n' "$result"
