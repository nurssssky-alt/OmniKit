#!/bin/sh
# Negative control: report differences; this is not an implemented initializer.
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
output=$(mktemp -d "${TMPDIR:-/tmp}/omnikit-url-setters.XXXXXX")
remote=$(ssh -o BatchMode=yes "$host" /var/jb/usr/bin/mktemp -d /var/jb/tmp/omnikit-url-setters.XXXXXX)
cleanup() {
    ssh -o BatchMode=yes "$host" "/var/jb/usr/bin/unlink '$remote/device' 2>/dev/null || true; /var/jb/bin/rmdir '$remote' 2>/dev/null || true" || true
    rm -rf "$output"
}
trap cleanup EXIT HUP INT TERM
ssh -o BatchMode=yes "$host" "chmod 755 '$remote'"
cp "$here/setters.swift" "$output/main.swift"
xcrun swiftc -O "$output/main.swift" -o "$output/reference"
"$output/reference" > "$output/reference.tsv"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" -c "$here/IDNA.c" -o "$output/IDNA.o"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" -fobjc-arc -c "$here/Setters.m" -o "$output/Setters.o"
xcrun swiftc -O -package-name OmniKitURL -target arm64-apple-ios15.0 -sdk "$sdk" -import-objc-header "$here/Setters.h" "$here/URLParser.swift" "$output/main.swift" "$output/IDNA.o" "$output/Setters.o" -Xlinker -licucore -o "$output/device"
ldid -S "$output/device"
scp -O -q "$output/device" "$host:$remote/device"
ssh -o BatchMode=yes "$host" "chmod 755 '$remote/device' && /var/jb/usr/bin/su mobile -c '$remote/device'" > "$output/device.tsv"
python3 "$here/compare.py" "$output/reference.tsv" "$output/device.tsv" 2000 --observe
