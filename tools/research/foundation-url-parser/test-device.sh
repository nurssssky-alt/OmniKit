#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
output=$(mktemp -d "${TMPDIR:-/tmp}/omnikit-url-parser.XXXXXX")
remote=$(ssh -o BatchMode=yes "$host" /var/jb/usr/bin/mktemp -d /var/jb/tmp/omnikit-urlparser.XXXXXX)
cleanup() {
    ssh -o BatchMode=yes "$host" "/var/jb/usr/bin/unlink '$remote/device' 2>/dev/null || true; /var/jb/bin/rmdir '$remote' 2>/dev/null || true" || true
    rm -rf "$output"
}
trap cleanup EXIT HUP INT TERM
ssh -o BatchMode=yes "$host" "chmod 755 '$remote'"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" -c "$here/IDNA.c" -o "$output/IDNA.o"
for fixture in differential edge; do
    cp "$here/$fixture.swift" "$output/main.swift"
    xcrun swiftc -O "$output/main.swift" -o "$output/reference"
    "$output/reference" > "$output/reference.tsv"
    xcrun swiftc -O -package-name OmniKitURL -target arm64-apple-ios15.0 -sdk "$sdk" "$here/URLParser.swift" "$output/main.swift" "$output/IDNA.o" -Xlinker -licucore -o "$output/device"
    ldid -S "$output/device"
    scp -O -q "$output/device" "$host:$remote/device"
    ssh -o BatchMode=yes "$host" "chmod 755 '$remote/device' && /var/jb/usr/bin/su mobile -c '$remote/device'" > "$output/device.tsv"
    expected=2000
    [ "$fixture" != edge ] || expected=48
    printf '%s: ' "$fixture"
    python3 "$here/compare.py" "$output/reference.tsv" "$output/device.tsv" "$expected"
done
