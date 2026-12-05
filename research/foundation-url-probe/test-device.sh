#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
output=/tmp/omnikit-url-differential
remote=/var/jb/tmp/omnikit-url-probe
mkdir -p "$output"
xcrun swiftc -O "$here/differential.swift" -o "$output/reference"
"$output/reference" > "$output/reference.tsv"
xcrun swiftc -O -target arm64-apple-ios15.0 -sdk "$sdk" "$here/differential.swift" -o "$output/device"
ldid -S "$output/device"
ssh "$host" "mkdir -p $remote"
scp -O "$output/device" "$host:$remote/differential"
ssh "$host" "/var/jb/usr/bin/su mobile -c $remote/differential" > "$output/device.tsv"
python3 "$here/compare.py" "$output/reference.tsv" "$output/device.tsv"
