#!/bin/sh
# OmniLink — the P0 gate for the roadmap: can a fixture that names a newer
# SwiftCore entry point as a *system* import be made to run on iOS 16 by
# supplying a compatibility image, without changing the fixture itself?
#
# Variants share one client object compiled from client.c:
#   A  client-system   bound to /usr/lib/swift/libswiftCore.dylib  (control)
#   B  client-explicit linked with the adapter as its provider       (control)
#   C  client-system   + DYLD_INSERT_LIBRARIES of the adapter named
#                      /usr/lib/swift/libswiftCore.dylib            (route 1)
#   D  client-system   + adapter on DYLD_LIBRARY_PATH                (route 2)
#   E  client-explicit linked against a wrong-name provider          (negative)
#
# A must fail with the missing symbol on a system that lacks it; B must pass;
# E is the wrong-provider control. C and D are the only results that say
# anything about the binding problem, and they are reported, not asserted.
#
# Usage: test-binding-gate-device.sh [ssh-host]      (default: ipad)
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=${OUT:-/tmp/omnikit-omnilink}
remote=/var/jb/tmp/omnikit-omnilink

cc=${CC:-clang}
sdk=${SDKROOT:-${THEOS_SDK:-$HOME/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk}}
ld=${LD64_LLD:-ld64.lld}
# The iPhoneOS 16.5 SDK stub does not declare the newer entry points, so the
# system-bound control is linked against `sdk-stub`, which adds exactly those
# names to an otherwise untouched stub. Anything the runtime must export is
# then visible to the link step the same way a newer SDK would make it.
bind_stub="$here/sdk-stub/usr/lib/swift"

mkdir -p "$out"
compile() { "$cc" -target arm64-apple-ios16.0 -isysroot "$sdk" -O0 -c "$1" -o "$2"; }
link() {
    "$ld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
        -L"$bind_stub" -lswiftCore -lSystem -lobjc "$@"
}

compile "$here/adapter.c" "$out/adapter.o"
compile "$here/client.c" "$out/client.o"

link "$out/adapter.o" -dylib -install_name /usr/lib/swift/libswiftCore.dylib \
    -o "$out/libswiftCore-omnikit.dylib"
link "$out/adapter.o" -dylib -install_name @rpath/libWrongProvider.dylib \
    -o "$out/libWrongProvider.dylib"
link "$out/client.o" -o "$out/client-system"
link "$out/client.o" "$out/libswiftCore-omnikit.dylib" -o "$out/client-explicit"
link "$out/client.o" "$out/libWrongProvider.dylib" -o "$out/client-wrong"

# The system-bound control must really name libswiftCore for the new symbol.
${OBJDUMP:-llvm-objdump} --macho --bind "$out/client-system" 2>/dev/null |
    grep -q 'libswiftCore.*swift_getTypeByMangledNameInContext2' ||
    ${NM:-llvm-nm} -um "$out/client-system" | grep -q 'from libswiftCore' ||
    { echo 'FAIL: client-system is not bound to libswiftCore' >&2; exit 1; }

for binary in client-system client-explicit client-wrong libswiftCore-omnikit.dylib libWrongProvider.dylib; do
    ~/.cache/omnikit-swift/linux/iphone/bin/ldid -S "$out/$binary"
done

ssh "$host" "mkdir -p $remote"
scp -O "$out/client-system" "$out/client-explicit" "$out/client-wrong" \
    "$out/libswiftCore-omnikit.dylib" "$out/libWrongProvider.dylib" "$host:$remote/"
ssh "$host" "chmod 755 $remote/*" 

ssh "$host" "PROBE_DIR=$remote /var/jb/bin/sh -s" <<'REMOTE'
set -u
run() {
    label=$1
    shift
    output=$("$@" 2>&1)
    status=$?
    first=$(printf '%s' "$output" | head -1)
    echo "$label: exit=$status $first"
}
as_mobile() { /var/jb/usr/bin/su mobile -c "$1"; }

run A-control      as_mobile "$PROBE_DIR/client-system"
run B-explicit     as_mobile "$PROBE_DIR/client-explicit"
run E-wrong        as_mobile "$PROBE_DIR/client-wrong"
run C-insert-named as_mobile "DYLD_INSERT_LIBRARIES=$PROBE_DIR/libswiftCore-omnikit.dylib $PROBE_DIR/client-system"
run D-library-path as_mobile "DYLD_LIBRARY_PATH=$PROBE_DIR $PROBE_DIR/client-system"
REMOTE
