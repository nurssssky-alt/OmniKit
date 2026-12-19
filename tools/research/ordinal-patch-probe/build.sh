#!/bin/sh
# Build the ordinal-patch probe artifacts for arm64 iOS.
#
# Outputs under OUT (default /tmp/omnikit-ordinal-patch):
#   client          imports _$ss20__StaticArrayStorageCN from libswiftCore only
#   client4         same import, with the provider also a dependency (ordinal 4)
#   libOmniKitStaticArrays.dylib  stub exporter (same install name as packaged)
#   spawnpatch      suspended-spawn + import-ordinal patcher (root, signed
#                   with the task_for_pid-allow entitlement)
#   combined/       Observation-identity carrier used by the Claude test
#
# Toolchain: Theos Linux iPhoneOS 16.5 SDK, host clang for arm64 objects, an
# LLD that emits LC_DYLD_CHAINED_FIXUPS (LLD 21 from the SwiftPM darwin
# artifact bundle; the Theos LLD 23 does emit them too, but the older LLD 13
# host bin does not), and ldid for ad-hoc signing.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
out=${OUT:-/tmp/omnikit-ordinal-patch}
sdk=${SDK:-$HOME/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk}
theos_bin=${THEOS_BIN:-$HOME/.cache/omnikit-theos/toolchain/linux/iphone/bin}
host_bin=${HOST_BIN:-$HOME/.cache/omnikit-theos/toolchain/linux/host/bin}
ld64_lld=${LD64_LLD:-$HOME/.swiftpm/swift-sdks/darwin.artifactbundle/toolset/bin/orig/ld64.lld}
clang=${CC:-$host_bin/clang}
sign=${LDID:-$theos_bin/ldid}

mkdir -p "$out/stub/usr/lib/swift" "$out/combined"
# Stub libswiftCore: the SDK stub does not declare the newer symbol, so copy
# the existing research stub from binding-gate.
cp "$here/../binding-gate/sdk-stub/usr/lib/swift/libswiftCore.tbd" \
    "$out/stub/usr/lib/swift/libswiftCore.tbd"
core_stub="$out/stub/usr/lib/swift/libswiftCore.tbd"

compile() { "$clang" -target arm64-apple-ios16.0 -isysroot "$sdk" -O2 "$@"; }
link() { "$ld64_lld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" "$@"; }

# Provider stub: same install name and single export as the packaged library.
compile -c "$here/provider.c" -o "$out/provider.o"
link "$out/provider.o" -dylib -install_name @rpath/libOmniKitStaticArrays.dylib \
    -o "$out/libOmniKitStaticArrays.dylib" 2>/dev/null
"$sign" -S "$out/libOmniKitStaticArrays.dylib"

# Client: libswiftCore import only (3 dependencies: core, System, objc).
compile -c "$here/client.c" -o "$out/client.o"
link "$out/client.o" "$core_stub" -lSystem -lobjc -o "$out/client" 2>/dev/null
"$sign" -S "$out/client"

# Client4: the same import plus the provider as the fourth dependency.
link "$out/client.o" "$core_stub" -lSystem -lobjc "$out/libOmniKitStaticArrays.dylib" \
    -o "$out/client4" 2>/dev/null
"$sign" -S "$out/client4"

# spawnpatch with the entitlement that lets task_for_pid succeed on the iPad.
compile -c "$here/spawnpatch.c" -o "$out/spawnpatch.o"
link "$out/spawnpatch.o" -lSystem -lobjc -o "$out/spawnpatch" 2>/dev/null
"$sign" -S"$here/entitlements.plist" "$out/spawnpatch"

# Combined Observation carrier: copy the packaged Observation library under an
# @rpath install name and wrap it with an image that has the Observation
# install name and also exports the StaticArrayStorage alias.
if [ -f "${PACKAGED:-/tmp/pkgcompat/var/jb/Library/OmniKit/libswiftObservation.dylib}" ]; then
    cp "${PACKAGED:-/tmp/pkgcompat/var/jb/Library/OmniKit/libswiftObservation.dylib}" \
        "$out/combined/obs-real.dylib"
    "$theos_bin/install_name_tool" -id @rpath/obs-real.dylib "$out/combined/obs-real.dylib"
    "$sign" -S "$out/combined/obs-real.dylib"
    compile -c "$here/combined.c" -o "$out/combined/combined.o"
    link "$out/combined/combined.o" -dylib \
        -install_name /usr/lib/swift/libswiftObservation.dylib \
        -reexport_library "$out/combined/obs-real.dylib" -L"$sdk/usr/lib" -lSystem -lobjc \
        -o "$out/combined/libswiftObservation.dylib" 2>/dev/null
    "$sign" -S "$out/combined/libswiftObservation.dylib"
fi

echo "built $out"
