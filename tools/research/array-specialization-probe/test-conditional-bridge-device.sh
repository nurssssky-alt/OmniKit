#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-conditional-probe
remote=/var/jb/tmp/omnikit-conditional-probe
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
old=${OLD_SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
mkdir -p "$out"
xcrun swiftc -O -Xfrontend -disable-readonly-static-objects -target arm64-apple-ios15.0 -sdk "$old" "$here/conditional-cases.swift" -o "$out/baseline"
xcrun swiftc -O -Xfrontend -disable-readonly-static-objects -target arm64-apple-ios18.0 -sdk "$sdk" -emit-ir "$here/conditional-cases.swift" -o "$out/original.ll"
python3 - "$out/original.ll" "$out/client.ll" <<'PY'
import pathlib, sys
s = pathlib.Path(sys.argv[1]).read_text()
old = '$sSa10FoundationE34_conditionallyBridgeFromObjectiveC_6resultSbSo7NSArrayC_SayxGSgztFZ'
if old not in s:
    raise SystemExit('missing expected bridge call')
pathlib.Path(sys.argv[2]).write_text(s.replace(old, 'omnikit_conditional_bridge'))
PY
xcrun clang -target arm64-apple-ios18.0 -isysroot "$sdk" -c "$out/client.ll" -o "$out/client.o"
xcrun swiftc -O -parse-as-library -whole-module-optimization -target arm64-apple-ios15.0 -sdk "$old" -c "$here/eager-bridge-value.swift" "$here/eager-conditional-bridge.swift" -o "$out/bridge.o"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$old" -c "$here/../swift-metadata-probe/adapter.c" -o "$out/metadata.o"
xcrun swiftc -target arm64-apple-ios18.0 -sdk "$sdk" "$out/client.o" "$out/bridge.o" "$out/metadata.o" -o "$out/client"
ldid -S "$out/baseline"
ldid -S "$out/client"
ssh "$host" "mkdir -p $remote"
scp -O "$out/baseline" "$out/client" "$host:$remote/"
expected='good=true count=2
bad=false result=nil
strings=true value=text
numbers=true sum=3
any=true count=2
empty=true count=0
optional=true count=2 secondNil=true
nullableNull=true isNil=false
anyNull=true isNSNull=true
nested=true shape=inner-nil
optionalAny=true isNSNull=true
triple=true shape=inner-nil
nestedNull=true shape=value
fraction=false value=-1
boolInt=true value=1
customAfterBridge=2
custom=true value=text
customAfterAccess=2
customReject=false isNil=true
partial=false isNil=true calls=2
last=false isNil=true calls=3
partialReleased=1'
expected_candidate=$expected
for mode in baseline client; do
    result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c $remote/$mode" 2>&1)
    wanted=$expected
    [ "$mode" = baseline ] || wanted=$expected_candidate
    [ "$result" = "$wanted" ] || { printf 'FAIL %s: %s\n' "$mode" "$result" >&2; exit 1; }
done
echo 'PASS: conditional bridge matches selected baseline outcomes'
