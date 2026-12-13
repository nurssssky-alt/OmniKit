#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${1:?provide an empty output directory}
mkdir -p "$out"
work=$(mktemp -d)
app="$work/ChangeProbe.app"
mkdir "$app"
id=com.nurssssky.omnikit.changeprobe
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
[[ $(xcrun --sdk iphonesimulator --show-sdk-version) == 18.5 ]]
xcrun swiftc -parse-as-library -sdk "$sdk" -target "$(uname -m)-apple-ios18.0-simulator" "$here/Reference.swift" -o "$app/ChangeProbe"
cat > "$app/Info.plist" <<EOF
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>ChangeProbe</string>
<key>CFBundleIdentifier</key><string>$id</string>
<key>CFBundleName</key><string>ChangeProbe</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>MinimumOSVersion</key><string>18.0</string>
<key>UIDeviceFamily</key><array><integer>2</integer></array>
<key>UILaunchScreen</key><dict/>
</dict></plist>
EOF
codesign -s - "$app"
sim=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
print(next(d["udid"] for runtime,devices in json.load(sys.stdin)["devices"].items() if runtime.endswith("iOS-18-5") for d in devices if d["name"].startswith("iPad") and d["state"]=="Shutdown"))')
trap 'xcrun simctl shutdown "$sim"; rm -rf "$work"' EXIT
xcrun simctl bootstatus "$sim" -b
xcrun simctl install "$sim" "$app"
data=$(xcrun simctl get_app_container "$sim" "$id" data)
trace="$data/Documents/trace.json"
[[ ! -e "$trace" ]]
xcrun simctl launch "$sim" "$id"
for ((i=0;i<90;i++)); do
    if [[ -s "$trace" ]] && python3 -c 'import json,sys; sys.exit(json.load(open(sys.argv[1]))["completed"] is not True)' "$trace"; then
        python3 -m json.tool "$trace" > "$out/trace.json"
        exit 0
    fi
    sleep 1
done
echo 'Missing SwiftUI trace after 90 seconds' >&2
exit 1
