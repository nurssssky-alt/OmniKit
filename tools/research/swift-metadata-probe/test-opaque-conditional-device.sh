#!/bin/sh
# Conditional-conformance probe: build the owned provider library, the C
# metadata client and the Swift client with the Linux toolchain only, then run
# them on the device as mobile. No xcrun or host home paths are assumed.
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
theos=${THEOS:-$HOME/.cache/omnikit-theos}
sdk=${SDK:-$theos/sdks/iPhoneOS16.5.sdk}
tc=${TC:-$theos/toolchain/linux/iphone}
lldid=${LDID:-$HOME/.cache/omnikit-swift/linux/iphone/bin/ldid}
out=${OUT:-/tmp/omnikit-opaque-conditional}
remote=/var/jb/tmp/omnikit-opaque-conditional

# The split toolchain's swift-driver needs this host library.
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
for tool in "$tc/bin/swift-frontend" "$tc/bin/clang" "$tc/bin/ld64.lld" "$lldid"; do
    [ -x "$tool" ] || { echo "FAIL: missing tool $tool" >&2; exit 1; }
done

mkdir -p "$out"

"$tc/bin/swift-frontend" -target arm64-apple-ios16.0 -sdk "$sdk" \
    -resource-dir "$tc/lib/swift" -parse-as-library -enable-library-evolution \
    -module-name OpaqueProbe -emit-module-path "$out/OpaqueProbe.swiftmodule" \
    -emit-module -emit-object -primary-file "$here/OpaqueProvider.swift" \
    -o "$out/opaque.o"
"$tc/bin/ld64.lld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    -L"$sdk/usr/lib/swift" -ignore_auto_link -lswiftCore -lSystem -dylib -lobjc \
    -install_name @rpath/libOpaqueProbe.dylib "$out/opaque.o" -o "$out/libOpaqueProbe.dylib"

"$tc/bin/clang" -target arm64-apple-ios16.0 -isysroot "$sdk" \
    -c "$here/adapter.c" -o "$out/adapter.o"
"$tc/bin/clang" -target arm64-apple-ios16.0 -isysroot "$sdk" \
    -c "$here/OpaqueMetadata.c" -o "$out/metadata.o"
"$tc/bin/ld64.lld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    -L"$sdk/usr/lib/swift" -lswiftCore -lSystem -lobjc -rpath @executable_path \
    "$out/metadata.o" "$out/adapter.o" -o "$out/metadata"

"$tc/bin/swift-frontend" -target arm64-apple-ios16.0 -sdk "$sdk" \
    -resource-dir "$tc/lib/swift" -module-name OpaqueClient \
    -I "$out" -emit-object "$here/OpaqueClient.swift" -o "$out/client.o"
"$tc/bin/ld64.lld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    -L"$out" -L"$sdk/usr/lib/swift" -lOpaqueProbe -lswiftCore -lSystem -lobjc \
    -rpath @executable_path "$out/client.o" "$out/adapter.o" -o "$out/client"

"$lldid" -S "$out/libOpaqueProbe.dylib"
"$lldid" -S "$out/metadata"
"$lldid" -S "$out/client"

if ! ssh -o BatchMode=yes -o ConnectTimeout=4 "$host" true >/dev/null 2>&1; then
    echo "NOT RUN: $host is not reachable over ssh"
    echo 'PASS: local conditional-probe build succeeded'
    exit 0
fi

ssh "$host" "mkdir -p $remote"
scp -O "$out/libOpaqueProbe.dylib" "$out/client" "$out/metadata" "$host:$remote/"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'DYLD_LIBRARY_PATH=$remote $remote/client'" 2>&1)
[ "$result" = 'PASS: opaque conformance' ] || { printf 'FAIL: %s\n' "$result" >&2; exit 1; }
echo "$result"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'DYLD_LIBRARY_PATH=$remote $remote/metadata'" 2>&1)
[ "$result" = 'PASS: opaque metadata and state match' ] || { printf 'FAIL: %s\n' "$result" >&2; exit 1; }
echo "$result"
