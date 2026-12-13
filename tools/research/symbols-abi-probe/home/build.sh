#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
stage=${1:?expected frozen stage}
reference=${2:?expected native.txt}
app=${3:?expected output .app}
sdk=${SDK:-${THEOS:?set THEOS or SDK}/sdks/iPhoneOS16.5.sdk}
grep -Fxq 'PASS: effects client' "$reference"
hash=$(cd "$stage" && sha256sum effects)
grep -Fxq "$hash" "$stage/clients.sha256"
mkdir "$app"
mkdir "$app/Symbols.framework"
cp "$stage/Symbols.framework/Symbols" "$app/Symbols.framework/"
cp "$stage/effects" "$stage/libOmniKitSwiftMetadata.dylib" "$here/Info.plist" "$app/"
cp "$reference" "$app/native.txt"
magick -size 152x152 xc:'#142140' -fill none -stroke '#73e8cd' -strokewidth 11 \
    -draw 'circle 76,76 76,25' -stroke white -strokewidth 8 \
    -draw 'polyline 52,76 69,93 103,59' -alpha off PNG24:"$app/Icon.png"
clang -target arm64-apple-ios15.0 -isysroot "$sdk" -fobjc-arc -fuse-ld=lld \
    -framework UIKit -framework Foundation "$here/main.m" -o "$app/OmniSymbols"
ldid -S "$app/OmniSymbols"
(cd "$app" && echo "$hash" | sha256sum -c -)
