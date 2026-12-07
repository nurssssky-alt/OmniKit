#!/bin/sh
# Build only; do not install or change an existing application.
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=${OUT:-/tmp/omnikit-ios18-observation-fixture}
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
mkdir -p "$out"
out=$(CDPATH= cd -- "$out" && pwd)
app="$out/Payload/OmniKitObservation.app"
mkdir -p "$app"
cp "$here/Info.plist" "$app/Info.plist"
python3 - "$app/Info.plist" <<'PY'
import plistlib, sys
with open(sys.argv[1], "rb") as file:
    info = plistlib.load(file)
if info.get("MinimumOSVersion") != "18.0" or 2 not in info.get("UIDeviceFamily", []):
    raise SystemExit("fixture must require iOS 18 and support iPad")
PY
xcrun swiftc -parse-as-library -target arm64-apple-ios18.0 -sdk "$sdk" -swift-version 5 \
    "$here/main.swift" -o "$app/OmniKitObservation"
ldid -S "$app/OmniKitObservation"
xcrun vtool -show-build "$app/OmniKitObservation" | grep -q 'minos 18.0'
xcrun dyld_info -linked_dylibs "$app/OmniKitObservation" | grep -q '/usr/lib/swift/libswiftObservation.dylib'
(cd "$out" && zip -qr "$out/OmniKitObservation.ipa" Payload)
echo "Built iOS 18 fixture: $out/OmniKitObservation.ipa"
echo 'The ad-hoc signature is not a development provisioning profile.'
