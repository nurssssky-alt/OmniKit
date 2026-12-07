#!/bin/sh
set -eu
[ "$#" -eq 2 ] || { echo "Usage: $0 normal.deb experimental.deb" >&2; exit 2; }
work=$(mktemp -d /tmp/omnikit-package-gate.XXXXXX)
trap 'rm -rf "$work"' EXIT
for name in normal experimental; do
    case "$name" in normal) package=$1 ;; experimental) package=$2 ;; esac
    tar -xOf "$package" data.tar.lzma | tar -tJf - > "$work/$name.txt"
done
if grep -Eq 'OmniKitEarlyLaunch|libswiftObservation|libswift_errno|libswift_signal|libswift_stdio|Swift-LICENSE' "$work/normal.txt"; then
    echo 'FAIL: experimental files found in normal package'; exit 1
fi
for path in 'OmniKitEarlyLaunch.dylib' 'libswiftObservation.dylib' 'libswift_errno.dylib' 'libswift_signal.dylib' 'libswift_stdio.dylib' 'Swift-LICENSE.txt'; do
    grep -Fq "$path" "$work/experimental.txt" || { echo "FAIL: missing $path"; exit 1; }
done
echo 'PASS: experimental components are absent from the normal package'
