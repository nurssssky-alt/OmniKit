#!/bin/sh
# Owned command-line fixture; does not inject into SpringBoard or install a package.
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -- "$here/../../.." && pwd)
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
work=$(mktemp -d "${TMPDIR:-/tmp}/omnikit-observations-async.XXXXXX")
remote=$(ssh -o BatchMode=yes "$host" /var/jb/usr/bin/mktemp -d /var/jb/tmp/omnikit-observations.XXXXXX)
cleanup() {
    ssh -o BatchMode=yes "$host" "/var/jb/usr/bin/unlink '$remote/client' 2>/dev/null || true; /var/jb/usr/bin/unlink '$remote/libswiftObservation.dylib' 2>/dev/null || true; /var/jb/bin/rmdir '$remote' 2>/dev/null || true" || true
    rm -rf "$work"
}
trap cleanup EXIT HUP INT TERM
python3 "$here/adapt.py" "$here/Observations.swift" "$work/Adapted.swift"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" -c "$root/Tweaks/Compatibility/Observation/Bridge.c" -o "$work/Bridge.o"
xcrun swiftc -emit-library -emit-module -module-name Observation -enable-library-evolution -target arm64-apple-ios15.0 -sdk "$sdk" -swift-version 5 "$root"/Tweaks/Compatibility/Observation/Sources/*.swift "$work/Adapted.swift" "$work/Bridge.o" -Xlinker -install_name -Xlinker /usr/lib/swift/libswiftObservation.dylib -o "$work/libswiftObservation.dylib" >"$work/library-build.log" 2>&1 || { cat "$work/library-build.log"; exit 1; }
xcrun swiftc -parse-as-library -target arm64-apple-ios15.0 -sdk "$sdk" -I "$work" "$work/libswiftObservation.dylib" "$here/client.swift" -o "$work/client"
ldid -S "$work/libswiftObservation.dylib"
ldid -S "$work/client"
scp -O -q "$work/client" "$work/libswiftObservation.dylib" "$host:$remote/"
ssh -o BatchMode=yes "$host" "chmod 755 '$remote' '$remote/client' '$remote/libswiftObservation.dylib'"
result=$(ssh -o BatchMode=yes "$host" "/var/jb/usr/bin/timeout 15 /var/jb/usr/bin/su mobile -c 'DYLD_INSERT_LIBRARIES=$remote/libswiftObservation.dylib $remote/client'")
[ "$result" = 'PASS: first and changed observation' ] || { printf 'FAIL: %s\n' "$result"; exit 1; }
printf '%s\n' "$result"
