#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
build=/tmp/omnikit-observation-build
remote=/var/jb/tmp/omnikit-observation-sdk-client
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
[ -f "$build/libswiftObservation.dylib" ] || { echo 'Build the experimental library with test-device.sh first'; exit 1; }
xcrun swiftc -target arm64-apple-ios17.0 -sdk "$sdk" -swift-version 5 "$here/sdk-client.swift" -o "$build/sdk-client"
ldid -S "$build/sdk-client"
ssh "$host" "mkdir -p $remote"
scp -O "$build/sdk-client" "$build/libswiftObservation.dylib" "$host:$remote/"
missing=$(ssh "$host" "/var/jb/usr/bin/su mobile -c '$remote/sdk-client'" 2>&1)
case "$missing" in
  *'Library not loaded: /usr/lib/swift/libswiftObservation.dylib'*) echo 'PASS: missing-library control' ;;
  *) echo "FAIL: unexpected negative control: $missing"; exit 1 ;;
esac
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'DYLD_PRINT_LIBRARIES=1 DYLD_LIBRARY_PATH=$remote $remote/sdk-client'" 2>&1)
case "$result" in
  *"/tmp/omnikit-observation-sdk-client/libswiftObservation.dylib"*'observation sdk client passed'*) ;;
  *) echo "FAIL: provider or behavior: $result"; exit 1 ;;
esac
echo 'PASS: new SDK client with experimental Observation'
