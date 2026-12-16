#!/bin/sh
# OmniLink — the P0 gate for the roadmap: can a fixture that names a newer
# SwiftCore entry point as a *system* import be made to run on iOS 16 by
# supplying a compatibility image, without changing the fixture itself?
#
# Variants share one client object compiled from client.c:
#   A  client-system   bound to /usr/lib/swift/libswiftCore.dylib  (control)
#   B  client-explicit linked with the adapter as its provider       (control)
#   C  client-system   + DYLD_INSERT_LIBRARIES of the provider.
#   D  client-system   + provider directory on DYLD_LIBRARY_PATH.
#   E  client-explicit linked against a wrong provider whose exports are
#      deliberately wrong; it must fail the lookup comparison (negative).
#   G  client-system   + both override variables at once.
#
# A must fail with the missing symbol on a system that lacks it; B must pass;
# E must fail. C, D and G report whether a loader override can redirect a
# dependency that already names /usr/lib/swift/libswiftCore.dylib.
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
# system-bound control cannot link against it alone. `sdk-stub` adds exactly
# those names to an untouched stub and keeps install name
# /usr/lib/swift/libswiftCore.dylib, so the control still records a dependency
# on the system library.
newstub="$here/sdk-stub/usr/lib/swift/libswiftCore.tbd"
sysstub="$sdk/usr/lib/swift/libswiftCore.tbd"

# A must fail with the missing symbol on a system that lacks it; B must pass;
# E must fail. C, D and G report whether a loader override can redirect a
# dependency that already names /usr/lib/swift/libswiftCore.dylib.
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
# The positional inputs ("$@") decide which image provides a symbol; the
# trailing -l flags satisfy only what those inputs leave unresolved.
# Each provider is named as a positional input, so it is listed as a dylib
# dependency and wins name lookup; the trailing SDK stubs only satisfy older
# symbols that those inputs leave unresolved. Order matters: the first input
# that defines a name wins.
# A direct path input becomes an LC_LOAD_DYLIB entry, so the client names the
# adapter as its dependency. A .tbd path input only satisfies unresolved
# symbols and records no dependency; the SDK stub does not list the newer
# names, hence the augmented stub is used for that purpose.
# Positional inputs decide the recorded dependency; a dylib given by path is
# listed as its own LC_LOAD_DYLIB, while trailing -l flags only resolve what
# stays unresolved. Each provider gets an install name different from the
# system library, otherwise the link folds them into one dependency.
link() {
    "$ld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" "$@" -lSystem -lobjc
}

compile "$here/adapter.c" "$out/adapter.o"
compile "$here/client.c" "$out/client.o"

link "$out/adapter.o" "$sysstub" -dylib -install_name @rpath/libOmniKitCore.dylib -o "$out/libOmniKitCore.dylib"
compile "$here/wrong.c" "$out/wrong.o"
link "$out/wrong.o" -dylib -install_name @rpath/libWrongProvider.dylib -o "$out/libWrongProvider.dylib"

# A: the client names only libswiftCore, exactly like a third-party binary.
link "$out/client.o" "$newstub" "$sysstub" -o "$out/client-system"
# B/E: the client names a provider library as a dependency, found through an
# LC_RPATH equal to its own directory (the same layout as an app's Frameworks).
link "$out/client.o" "$out/libOmniKitCore.dylib" "$newstub" "$sysstub" \
    -rpath @executable_path -o "$out/client-explicit"
link "$out/client.o" "$out/libWrongProvider.dylib" "$newstub" "$sysstub" \
    -rpath @executable_path -o "$out/client-wrong"

# The system-bound control must really name libswiftCore for the new symbol.
${OBJDUMP:-llvm-objdump} --macho --lazy-bind "$out/client-system" 2>/dev/null |
    grep -q 'libswiftCore .*swift_getTypeByMangledNameInContext2' ||
    ${NM:-llvm-nm} -um "$out/client-system" | grep -q 'from libswiftCore' ||
    { echo 'FAIL: client-system is not bound to libswiftCore' >&2; exit 1; }

for binary in client-system client-explicit client-wrong libOmniKitCore.dylib libWrongProvider.dylib; do
    ~/.cache/omnikit-swift/linux/iphone/bin/ldid -S "$out/$binary"
done

ssh "$host" "mkdir -p $remote"
scp -O "$out/client-system" "$out/client-explicit" "$out/client-wrong" \
    "$out/libOmniKitCore.dylib" "$out/libWrongProvider.dylib" "$host:$remote/"
ssh "$host" "chmod 755 $remote/*" 

cat > "$out/remote.sh" <<'REMOTE'
set -u
run() {
    label="$1"
    command="$2"
    output=$(/var/jb/usr/bin/su mobile -c "$command; echo __RC__=\$?" 2>&1)
    status=$(printf '%s\n' "$output" | sed -n 's/^__RC__=//p' | tail -1)
    first=$(printf '%s\n' "$output" | grep -v '^__RC__=' | head -1)
    echo "$label: exit=$status $first"
}

# A: the client names only libswiftCore and must fail on iOS 16.
# B: the same source names our provider; it must pass.
# E: the same source names a wrong provider with a sentinel; it must fail.
# C/D/G: can a runtime override redirect a dependency that names libswiftCore?
run A-control      "$PROBE_DIR/client-system"
run B-explicit     "$PROBE_DIR/client-explicit"
run E-wrong        "$PROBE_DIR/client-wrong"
run C-insert-named "DYLD_INSERT_LIBRARIES=$PROBE_DIR/libOmniKitCore.dylib $PROBE_DIR/client-system"
run D-library-path "DYLD_LIBRARY_PATH=$PROBE_DIR $PROBE_DIR/client-system"
run G-both-paths   "DYLD_LIBRARY_PATH=$PROBE_DIR DYLD_INSERT_LIBRARIES=$PROBE_DIR/libOmniKitCore.dylib $PROBE_DIR/client-system"
REMOTE
scp -O "$out/remote.sh" "$host:$remote/remote.sh"
ssh "$host" "PROBE_DIR=$remote /var/jb/bin/sh $remote/remote.sh"
