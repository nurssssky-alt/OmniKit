#!/usr/bin/env bash
# Rebuild the `/usr/lib/swift/libswiftObservation.dylib` path-rewrite carrier
# (`/var/jb/tmp/np/liblibObservationc.dylib`) so it re-exports the real
# Observation backport instead of zero data stubs.
#
# `auto-carriers.py` gave the Observation carrier zero aliases for the nine
# Observation symbols Claude imports (the packaged libswiftObservation is not
# an SDK 16.5 TBD, so the analysis treated the whole module as missing). Those
# zero slots are never called in the packaged-insert chain, but the path
# rewrite of `/usr/lib/swift/libswiftObservation.dylib` -> `liblibObservationc`
# still binds Claude's Observation imports to them, so a metadata accessor
# like `$s7SwiftUI9LazyStateVMa`'s Observation dependency crashes on a NULL
# descriptor.
#
# The real module is the packaged `libswiftObservation.dylib`. Copy it under a
# stable `/var/jb/tmp/np/obs-real.dylib` install name, and make the carrier a
# re-export of that image, with the carrier's own install name unchanged
# (the path pairs file points there).
#
# Usage: ./build-observation-carrier.sh [--push]
#   --push  scp both images to the iPad
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)

toolchain="$HOME/.cache/omnikit-theos/toolchain/linux/iphone"
install_name="$toolchain/bin/install_name_tool"
sdk="$HOME/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk"
ld64_lld="$HOME/.swiftpm/swift-sdks/darwin.artifactbundle/toolset/bin/orig/ld64.lld"
ldid="$HOME/.cache/omnikit-swift/linux/iphone/bin/ldid"
packaged="${PACKAGED:-/var/jb/Library/OmniKit/libswiftObservation.dylib}"
carrier_install_name="/var/jb/tmp/np/liblibObservationc.dylib"
real_install_name="/var/jb/tmp/np/obs-real.dylib"

for tool in "$install_name" "$ld64_lld" "$ldid"; do
    [[ -x "$tool" ]] || { echo "FAIL: missing tool $tool" >&2; exit 1; }
done
[[ -d "$sdk" ]] || { echo "FAIL: missing SDK $sdk" >&2; exit 1; }
if [[ ! -f "$packaged" ]]; then
    # The packaged Observation library lives on the device; pull a scratch copy.
    scratch="${TMPDIR:-/tmp}/omnikit-obs-packaged.dylib"
    scp -qO ipad:/var/jb/Library/OmniKit/libswiftObservation.dylib "$scratch" 2>/dev/null || {
        echo "FAIL: missing packaged Observation library at $packaged" >&2
        exit 1
    }
    packaged="$scratch"
fi

work=$(mktemp -d)
trap 'rm -r "$work"' EXIT

# A copy of the real module under a distinct install name, so the carrier
# re-exports it without colliding with the system path being path-rewritten.
cp "$packaged" "$work/obs-real.dylib"
"$install_name" -id "$real_install_name" "$work/obs-real.dylib"
"$ldid" -S "$work/obs-real.dylib"

"$ld64_lld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    -dylib -install_name "$carrier_install_name" \
    -reexport_library "$work/obs-real.dylib" \
    -L"$sdk/usr/lib" -lSystem -lobjc -o "$work/liblibObservationc.dylib" 2>/dev/null
"$ldid" -S "$work/liblibObservationc.dylib"

install -Dm644 "$work/obs-real.dylib" "$here/obs-real.dylib"
install -Dm755 "$work/liblibObservationc.dylib" "$here/liblibObservationc.dylib"

if [[ "${1:-}" == "--push" ]]; then
    scp -qO "$here/obs-real.dylib" ipad:"$real_install_name"
    scp -qO "$here/liblibObservationc.dylib" ipad:"$carrier_install_name"
    ssh ipad "chmod 755 $real_install_name $carrier_install_name"
fi
echo "$here/liblibObservationc.dylib"
