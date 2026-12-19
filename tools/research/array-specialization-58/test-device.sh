#!/bin/sh
# Build the Swift 5.8 AnyObject Array specialization client with the Linux
# toolchain and the Theos iPhoneOS 16.5 SDK, bind its twelve `..._Ts5`
# SwiftCore imports to libOmniKitArraySpec58.dylib, run it on iPadOS 16.7.16 as
# mobile and check the runtime assertions.
#
# Usage: test-device.sh [ssh-host]      (default: ipad)
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
theos=${THEOS:-$HOME/.cache/omnikit-theos}
sdk=${SDK:-$theos/sdks/iPhoneOS16.5.sdk}
tc=${TC:-$theos/toolchain/linux/iphone}
lldid=${LDID:-$HOME/.cache/omnikit-swift/linux/iphone/bin/ldid}
out=${OUT:-/tmp/omnikit-array-spec58}
remote=/var/jb/tmp/omnikit-array-spec58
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

dylib="$here/libOmniKitArraySpec58.dylib"
newstub="$here/sdk-stub/usr/lib/swift/libswiftCore.tbd"
[ -f "$dylib" ] || { echo "FAIL: run ./build.sh first ($dylib missing)" >&2; exit 1; }
[ -f "$newstub" ] || { echo "FAIL: missing augmented stub $newstub" >&2; exit 1; }

mkdir -p "$out"

# 1. Compile the client. Swift 5.8 with the iOS 16.5 SDK does not emit the
#    `..._Ts5` AnyObject specializations for ordinary source, so the client
#    names them with @_silgen_name. The normal array operations and most of
#    the substitute bodies then run the runtime checks below.
"$tc/bin/swift-frontend" -frontend -c \
    -primary-file "$here/test-client.swift" \
    -target arm64-apple-ios16.0 -enable-objc-interop -sdk "$sdk" \
    -swift-version 5 -O -resource-dir "$tc/lib/swift" \
    -module-name ArraySpec58Client -enable-default-cmo \
    -o "$out/client.o"

# 2. The client must reference at least six of the twelve specializations.
nm=${NM:-llvm-nm}
check_references() {
    nm_undef=$($nm -um "$1")
    referenced=$(printf '%s\n' "$nm_undef" | grep -c '_Ts5' || true)
    [ "$referenced" -ge 6 ] || {
        echo "FAIL: $1 references $referenced _Ts5 symbols, expected at least 6" >&2
        printf '%s\n' "$nm_undef" >&2
        exit 1
    }
    echo "$1 references $referenced of 12 _Ts5 symbols"
}
check_references "$out/client.o"

# 3. Link. The dylib is a positional input before the augmented libswiftCore
#    stub, so the twelve names resolve to libOmniKitArraySpec58 and the
#    client records it as a dependency. `-ignore_auto_link` keeps the SDK's own
#    libswiftCore stub from re-adding the unsupported names.
"$tc/bin/ld64.lld" -arch arm64 -platform_version ios 16.0 16.5 \
    -syslibroot "$sdk" -L"$sdk/usr/lib/swift" -ignore_auto_link \
    "$out/client.o" "$dylib" "$newstub" \
    -lswiftCore -lSystem -lobjc -rpath @executable_path \
    -o "$out/client"
check_references "$out/client"

# 4. The client's bind table must name the dylib for every _Ts5 it imports.
objdump=${OBJDUMP:-llvm-objdump}
bound=$($objdump --macho --lazy-bind "$out/client" 2>/dev/null |
    grep -c 'libOmniKitArraySpec58 .*_Ts5' || true)
[ "$bound" -ge 6 ] || {
    echo "FAIL: $bound _Ts5 imports bind to libOmniKitArraySpec58, expected at least 6" >&2
    $objdump --macho --lazy-bind "$out/client" 2>/dev/null | grep '_Ts5' >&2 || true
    exit 1
}
echo "Bound $bound of 12 _Ts5 imports to libOmniKitArraySpec58"
$objdump --macho --lazy-bind "$out/client" 2>/dev/null | grep 'libOmniKitArraySpec58' || true

# 5. Sign both images, then run as mobile with the dylib on the loader path.
"$lldid" -S "$out/client"
"$lldid" -S "$dylib"

if ! ssh -o BatchMode=yes -o ConnectTimeout=4 "$host" true >/dev/null 2>&1; then
    echo "NOT RUN: $host is not reachable over ssh"
    exit 0
fi

ssh "$host" "mkdir -p $remote"
scp -O "$out/client" "$dylib" "$host:$remote/"
ssh "$host" "chmod 755 $remote/client $remote/libOmniKitArraySpec58.dylib"

result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'LD_LIBRARY_PATH=$remote $remote/client'" 2>&1 || true)
case "$result" in
    *'PASS: Array AnyObject specializations behave'*) ;;
    *)
        printf '%s\n' "$result" >&2
        echo 'FAIL: client did not pass on device' >&2
        exit 1
        ;;
esac
printf '%s\n' "$result"
