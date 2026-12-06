#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-materializing-bridge
remote=/var/jb/tmp/omnikit-materializing-bridge
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
mkdir -p "$out"
xcrun swiftc -O -D INDEX -target arm64-apple-ios18.0 -sdk "$sdk" -emit-ir "$here/bridge-diagnostic.swift" -o "$out/client.ll"
python3 - "$out/client.ll" "$out/redirect.ll" <<'PY'
import pathlib, sys
s = pathlib.Path(sys.argv[1]).read_text()
old = '$ss20__StaticArrayStorageCN'
bridge = '$sSa10FoundationE19_bridgeToObjectiveCSo7NSArrayCyF'
if old not in s or s.count(bridge) != 2:
    raise SystemExit('unexpected fixture IR')
s = s.replace(old, '$ss19__EmptyArrayStorageCN').replace(bridge, 'omnikit_bridge')
pathlib.Path(sys.argv[2]).write_text(s)
PY
xcrun clang -target arm64-apple-ios18.0 -isysroot "$sdk" -c "$out/redirect.ll" -o "$out/client.o"
xcrun swiftc -O -parse-as-library -target arm64-apple-ios18.0 -sdk "$sdk" -c "$here/materializing-bridge.swift" -o "$out/bridge.o"
xcrun clang -target arm64-apple-ios15.0 -isysroot /Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk -c "$here/../swift-metadata-probe/adapter.c" -o "$out/adapter.o"
xcrun swiftc -target arm64-apple-ios18.0 -sdk "$sdk" "$out/client.o" "$out/bridge.o" "$out/adapter.o" -o "$out/client"
ldid -S "$out/client"
ssh "$host" "mkdir -p $remote"
scp -O "$out/client" "$host:$remote/"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c $remote/client" 2>&1)
case "$result" in *'swift-count=3'*'storage-class=Swift.__EmptyArrayStorage'*'ns-count=3'*'ns-element=gamma'*) ;; *) printf 'FAIL: %s\n' "$result" >&2; exit 1 ;; esac
echo 'PASS: materialized String array bridges without modifying source metadata'
