#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
stage=${1:?expected frozen stage}
reference=${2:?expected native.txt}
app=${3:?expected output .app}
sdk=${SDK:-${THEOS:?set THEOS or SDK}/sdks/iPhoneOS16.5.sdk}

stage=$(cd "$stage" && pwd)
reference=$(cd "$(dirname "$reference")" && pwd)/$(basename "$reference")
app=$(cd "$(dirname "$app")" && pwd)/$(basename "$app")

# Fixed bundled scope: five SDK clients, their adapters, Symbols dependency.
clients=(effects transition arrays stress combined)
dylibs=(libOmniKitSwiftMetadata.dylib libOmniKitSwiftUI.dylib libOmniKitStaticArrays.dylib)

grep -Fxq 'PASS: effects client' "$reference"

# Full stage only; name what is missing instead of skipping silently.
missing=()
for file in "${clients[@]}" "${dylibs[@]}" Symbols.framework/Symbols clients.sha256; do
    [[ -f "$stage/$file" ]] || missing+=("$file")
done
(( ${#missing[@]} == 0 )) || { printf 'FAIL · full stage required; missing: %s\n' "${missing[*]}" >&2; exit 1; }

mkdir "$app"
mkdir "$app/Symbols.framework"
cp "$stage/Symbols.framework/Symbols" "$app/Symbols.framework/"
for file in "${clients[@]}" "${dylibs[@]}"; do cp "$stage/$file" "$app/"; done
cp "$here/Info.plist" "$app/"
cp "$reference" "$app/native.txt"
magick -size 152x152 xc:'#142140' -fill none -stroke '#73e8cd' -strokewidth 11 \
    -draw 'circle 76,76 76,25' -stroke white -strokewidth 8 \
    -draw 'polyline 52,76 69,93 103,59' -alpha off PNG24:"$app/Icon.png"
clang -target arm64-apple-ios15.0 -isysroot "$sdk" -fobjc-arc -fuse-ld=lld \
    -framework UIKit -framework Foundation "$here/main.m" -o "$app/OmniSymbols"
ldid -S "$app/OmniSymbols"

bash "$here/check.sh" "$stage" "$reference" "$app"
