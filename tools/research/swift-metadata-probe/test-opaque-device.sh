#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=${OUT:-/tmp/omnikit-opaque-probe}
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
old_sdk=${OLD_SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
remote=/var/jb/tmp/omnikit-opaque-probe
mkdir -p "$out"
xcrun swiftc -target arm64-apple-ios15.0 -sdk "$sdk" -module-name OpaqueProbe -emit-module -emit-library -enable-library-evolution "$here/OpaqueProvider.swift" -emit-module-path "$out/OpaqueProbe.swiftmodule" -o "$out/libOpaqueProbe.dylib"
xcrun swiftc -target arm64-apple-ios18.0 -sdk "$sdk" -I "$out" -L "$out" -lOpaqueProbe "$here/OpaqueClient.swift" -o "$out/baseline"
xcrun llvm-objdump --macho --bind "$out/baseline" | grep -q 'libswiftCore.*swift_getOpaqueTypeConformance2'
xcrun clang -target arm64-apple-ios15.0 -isysroot "$old_sdk" -c "$here/adapter.c" -o "$out/adapter.o"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$old_sdk" "$here/OpaqueMetadata.c" "$out/adapter.o" -L"$old_sdk/usr/lib/swift" -lswiftCore -o "$out/metadata"
xcrun swiftc -target arm64-apple-ios18.0 -sdk "$sdk" -I "$out" -L "$out" -lOpaqueProbe "$here/OpaqueClient.swift" "$out/adapter.o" -o "$out/client"
ldid -S "$out/client"
ldid -S "$out/libOpaqueProbe.dylib"
ldid -S "$out/metadata"
ssh "$host" "mkdir -p $remote"
scp -O "$out/client" "$out/metadata" "$out/libOpaqueProbe.dylib" "$host:$remote/"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'DYLD_LIBRARY_PATH=$remote $remote/client'" 2>&1)
[ "$result" = 'PASS: opaque conformance' ] || { printf 'FAIL: %s\n' "$result" >&2; exit 1; }
echo "$result"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'DYLD_LIBRARY_PATH=$remote $remote/metadata'" 2>&1)
[ "$result" = 'PASS: opaque metadata and state match' ] || { printf 'FAIL: %s\n' "$result" >&2; exit 1; }
echo "$result"
