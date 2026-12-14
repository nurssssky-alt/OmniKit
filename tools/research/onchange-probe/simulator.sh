#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${1:?provide an empty output directory}
mode=${2:-native}
minimum=18.0
flags=()
case "$mode" in
    native) ;;
    fallback)
        minimum=16.0
        flags=(-D OD_FALLBACK "$here/TwoValueOnChange.swift")
        ;;
    provider)
        minimum=16.0
        flags=(-D OD_PROVIDER)
        ;;
    *) exit 2 ;;
esac
mkdir -p "$out"
work=$(mktemp -d)
app="$work/ChangeProbe.app"
mkdir "$app"
id=com.nurssssky.omnikit.changeprobe.$mode
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
[[ $(xcrun --sdk iphonesimulator --show-sdk-version) == 18.5 ]]
if [[ $mode == provider ]]; then
    mkdir "$app/Frameworks"
    lib="$app/Frameworks/libProbeProvider.dylib"
    xcrun swiftc -sdk "$sdk" -target "$(uname -m)-apple-ios$minimum-simulator" \
        -parse-as-library -enable-library-evolution -emit-library -emit-module \
        -module-name ProbeProvider -emit-module-path "$work/ProbeProvider.swiftmodule" \
        -Xlinker -install_name -Xlinker @rpath/libProbeProvider.dylib \
        "$here/Provider.swift" "$here/TwoValueOnChange.swift" -o "$lib"
    codesign -f -s - "$lib"
    flags+=(-I "$work" "$lib" -Xlinker -rpath -Xlinker @executable_path/Frameworks)
fi
xcrun swiftc -parse-as-library -sdk "$sdk" -target "$(uname -m)-apple-ios$minimum-simulator" ${flags[@]+"${flags[@]}"} "$here/Reference.swift" -o "$app/ChangeProbe"
if [[ $mode == provider ]]; then
    xcrun nm -um "$app/ChangeProbe" > "$out/imports.txt"
    grep -E 'probeChange.*F \(from libProbeProvider\)$' "$out/imports.txt"
    grep -E 'probeChange.*FQOMQ \(from libProbeProvider\)$' "$out/imports.txt"
    if grep -E '8onChange|9onReceive|TwoValueOnChange' "$out/imports.txt"; then exit 1; fi
fi
cat > "$app/Info.plist" <<EOF
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>ChangeProbe</string>
<key>CFBundleIdentifier</key><string>$id</string>
<key>CFBundleName</key><string>ChangeProbe</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>MinimumOSVersion</key><string>$minimum</string>
<key>UIDeviceFamily</key><array><integer>2</integer></array>
<key>UILaunchScreen</key><dict/>
</dict></plist>
EOF
if [[ $mode == fallback ]]; then
    device="$out/ChangeProbe.app"
    mkdir "$device"
    cp "$app/Info.plist" "$device/"
    xcrun --sdk iphoneos swiftc -parse-as-library -sdk "$(xcrun --sdk iphoneos --show-sdk-path)" \
        -target arm64-apple-ios16.0 "${flags[@]}" "$here/Reference.swift" -o "$device/ChangeProbe"
    xcrun nm -u "$device/ChangeProbe" > "$out/imports.txt"
    if grep -F '8onChange' "$out/imports.txt"; then exit 1; fi
fi
codesign -s - "$app"
sim=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
print(next(d["udid"] for runtime,devices in json.load(sys.stdin)["devices"].items() if runtime.endswith("iOS-18-5") for d in devices if d["name"].startswith("iPad") and d["state"]=="Shutdown"))')
trap 'xcrun simctl uninstall "$sim" "$id"; xcrun simctl shutdown "$sim"; rm -rf "$work"' EXIT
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
