#!/bin/sh
set -eu
[ "$#" -eq 3 ] || { echo "Usage: $0 normal.deb experimental.deb libraries-only.deb" >&2; exit 2; }
work=$(mktemp -d /tmp/omnikit-package-gate.XXXXXX)
trap 'rm -rf "$work"' EXIT
for name in normal experimental libraries; do
    case "$name" in normal) package=$1 ;; experimental) package=$2 ;; libraries) package=$3 ;; esac
    dpkg-deb --fsys-tarfile "$package" > "$work/$name.tar"
    tar -tf "$work/$name.tar" > "$work/$name.txt"
    if [ "$name" = libraries ]; then
        grep -Eq '^(\./)?var/jb/Library/OmniKit/libOmniKitSwiftMetadata\.dylib$' "$work/$name.txt" ||
            { echo 'FAIL: missing metadata library'; exit 1; }
    elif grep -Fq 'libOmniKitSwiftMetadata' "$work/$name.txt"; then
        echo "FAIL: unexpected metadata library in $name"; exit 1
    fi
    if grep -Fq 'libOmniKitStaticArrays' "$work/$name.txt"; then
        echo "FAIL: static arrays found in $name without explicit opt-in"; exit 1
    fi
    prefs=$(grep -E '^(\./)?var/jb/Library/PreferenceBundles/OmniKitPrefs.bundle/OmniKitPrefs$' "$work/$name.txt")
    tar -xOf "$work/$name.tar" "$prefs" > "$work/$name-prefs"
done
for name in normal libraries; do
    if strings "$work/$name-prefs" | grep -q 'earlyLaunchEnabled'; then
        echo "FAIL: experimental settings found in $name package"; exit 1
    fi
done
if ! strings "$work/experimental-prefs" | grep -q 'earlyLaunchEnabled'; then
    echo 'FAIL: experimental settings missing from experimental package'; exit 1
fi
if grep -Eq 'OmniKitEarlyLaunch|libOmniKitSymbols|libOmniKitSwiftUI|libswiftObservation|libswiftSynchronization|libswift_errno|libswift_signal|libswift_stdio|Swift-LICENSE' "$work/normal.txt"; then
    echo 'FAIL: experimental files found in normal package'; exit 1
fi
for path in 'OmniKitEarlyLaunch.dylib' 'libOmniKitSymbols.dylib' 'libswiftObservation.dylib' 'libswift_errno.dylib' 'libswift_signal.dylib' 'libswift_stdio.dylib' 'Swift-LICENSE.txt'; do
    grep -Fq "$path" "$work/experimental.txt" || { echo "FAIL: missing $path"; exit 1; }
done
if grep -q 'OmniKitEarlyLaunch' "$work/libraries.txt"; then
    echo 'FAIL: early launch hook found in libraries-only package'; exit 1
fi
for path in 'libOmniKitSymbols.dylib' 'libOmniKitSwiftUI.dylib' 'libswiftObservation.dylib' 'libswiftSynchronization.dylib' 'libswift_errno.dylib' 'libswift_signal.dylib' 'libswift_stdio.dylib' 'Swift-LICENSE.txt'; do
    grep -Fq "$path" "$work/libraries.txt" || { echo "FAIL: missing $path in libraries-only package"; exit 1; }
done
echo 'PASS: normal, experimental, and libraries-only package contents' 
