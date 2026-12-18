#!/bin/sh
# Build the forwarding metadata adapter and a client that stubs the provider
# symbol, then run the index-width check on the device. No xcrun or host
# home paths are assumed; override SDK, CC, LDID, NM or OUT if needed.
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
sdk=${SDK:-$HOME/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk}
cc=${CC:-$HOME/.cache/omnikit-theos/toolchain/linux/iphone/bin/clang}
lldid=${LDID:-$HOME/.cache/omnikit-swift/linux/iphone/bin/ldid}
nm=${NM:-$HOME/.cache/omnikit-theos/toolchain/linux/iphone/bin/nm}
objdump=${OBJDUMP:-$(command -v llvm-objdump-13 || command -v llvm-objdump || true)}
# Host objdump may be GNU binutils, which cannot read Mach-O bind tables.
case $objdump in
    *llvm-objdump*) ;;
    *) objdump='' ;;
esac
out=${OUT:-/tmp/omnikit-opaque-index}
remote=/var/jb/tmp/omnikit-opaque-index

if [ ! -d "$sdk" ]; then
    echo "FAIL: missing SDK at $sdk" >&2
    exit 1
fi
for tool in "$cc" "$lldid" "$nm"; do
    [ -x "$tool" ] || { echo "FAIL: missing tool $tool" >&2; exit 1; }
done
command -v scp >/dev/null 2>&1 || { echo 'FAIL: missing scp' >&2; exit 1; }
command -v ssh >/dev/null 2>&1 || { echo 'FAIL: missing ssh' >&2; exit 1; }

mkdir -p "$out"
swift_core=$sdk/usr/lib/swift/libswiftCore.tbd

# The adapter exports swift_getOpaqueTypeMetadata2 etc. and forwards to
# libswiftCore; a dylib build documents the shipped shape of the fix.
"$cc" -target arm64-apple-ios16.0 -isysroot "$sdk" -fuse-ld=lld \
    -dynamiclib -install_name @rpath/libOmniKitMetadataProbe.dylib \
    -Wl,-undefined,dynamic_lookup \
    "$here/adapter.c" "$swift_core" -o "$out/libOmniKitMetadataProbe.dylib"

# The client defines swift_getOpaqueTypeMetadata itself, so the adapter's
# forwarding call resolves to the stub and its recorded index is observed.
"$cc" -target arm64-apple-ios16.0 -isysroot "$sdk" -fuse-ld=lld \
    "$here/opaque-index-device-test.c" "$here/adapter.c" "$swift_core" \
    -o "$out/omnikit-opaque-index-bin"

# Link verification is best effort: LLVM objdump may be unavailable. Chained
# calls will not appear as bind entries, so the symbol table is checked first.
"$nm" -P -m "$out/libOmniKitMetadataProbe.dylib" \
    | grep -q '(__TEXT,__text) external _swift_getOpaqueTypeMetadata2$' \
    || { echo 'FAIL: adapter does not export swift_getOpaqueTypeMetadata2' >&2; exit 1; }
"$nm" -P -m "$out/libOmniKitMetadataProbe.dylib" \
    | grep -q '(from libswiftCore)' \
    || { echo 'FAIL: adapter does not link libswiftCore' >&2; exit 1; }
if [ -n "$objdump" ]; then
    "$objdump" --macho --lazy-bind "$out/libOmniKitMetadataProbe.dylib" \
        | grep -q 'libswiftCore.*_swift_getOpaqueTypeMetadata$' \
        || { echo 'FAIL: adapter does not lazy-bind swift_getOpaqueTypeMetadata from libswiftCore' >&2; exit 1; }
    "$objdump" --macho --dylibs-used "$out/libOmniKitMetadataProbe.dylib" \
        | grep -q '@rpath/libOmniKitMetadataProbe.dylib' \
        || { echo 'FAIL: adapter install name is not @rpath/libOmniKitMetadataProbe.dylib' >&2; exit 1; }
fi
"$nm" -P -m "$out/omnikit-opaque-index-bin" \
    | grep -q '(__TEXT,__text) external _swift_getOpaqueTypeMetadata$' \
    || { echo 'FAIL: client does not define the swift_getOpaqueTypeMetadata stub' >&2; exit 1; }

"$lldid" -S "$out/omnikit-opaque-index-bin"
"$lldid" -S "$out/libOmniKitMetadataProbe.dylib"

if ! ssh -o BatchMode=yes -o ConnectTimeout=3 "$host" true >/dev/null 2>&1; then
    echo "NOT RUN: $host is not reachable over ssh"
    echo 'PASS: local build and link checks succeeded'
    exit 0
fi

ssh "$host" "mkdir -p $remote"
scp -O "$out/omnikit-opaque-index-bin" "$out/libOmniKitMetadataProbe.dylib" "$host:$remote/"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c '$remote/omnikit-opaque-index-bin'" 2>&1)
case $result in
    'PASS: opaque metadata index retains its upper 32 bits'*) echo "$result" ;;
    *) printf 'FAIL: %s\n' "$result" >&2; exit 1 ;;
esac
