#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-unconditional-probe
remote=/var/jb/tmp/omnikit-unconditional-probe
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
old=${OLD_SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
mkdir -p "$out"
xcrun swiftc -O -Xfrontend -disable-readonly-static-objects -target arm64-apple-ios15.0 -sdk "$old" "$here/unconditional-cases.swift" -o "$out/baseline"
xcrun swiftc -O -Xfrontend -disable-readonly-static-objects -target arm64-apple-ios18.0 -sdk "$sdk" -emit-ir "$here/unconditional-cases.swift" -o "$out/original.ll"
python3 - "$out/original.ll" "$out/client.ll" <<'PY'
import pathlib, sys
s = pathlib.Path(sys.argv[1]).read_text()
old = '$sSa10FoundationE36_unconditionallyBridgeFromObjectiveCySayxGSo7NSArrayCSgFZ'
if old not in s:
    raise SystemExit('missing expected bridge call')
slow = '$ss12_ArrayBufferV19_getElementSlowPathyyXlSiFyXl_Ts5'
if slow not in s:
    raise SystemExit('missing expected slow-path import')
pathlib.Path(sys.argv[2]).write_text(s.replace(old, 'omnikit_unconditional_bridge').replace(slow, 'omnikit_array_slow_path'))
PY
xcrun clang -target arm64-apple-ios18.0 -isysroot "$sdk" -c "$out/client.ll" -o "$out/client.o"
xcrun swiftc -O -parse-as-library -whole-module-optimization -target arm64-apple-ios15.0 -sdk "$old" -c "$here/eager-bridge-value.swift" "$here/eager-unconditional-bridge.swift" -o "$out/bridge.o"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$old" -c "$here/../swift-metadata-probe/adapter.c" -o "$out/metadata.o"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$old" -c "$here/slow-path.c" -o "$out/slow.o"
xcrun swiftc -O -parse-as-library -target arm64-apple-ios15.0 -sdk "$old" -c "$here/slow-path-metadata.swift" -o "$out/slow-metadata.o"
xcrun swiftc -target arm64-apple-ios18.0 -sdk "$sdk" "$out/slow.o" "$out/slow-metadata.o" "$out/client.o" "$out/bridge.o" "$out/metadata.o" -o "$out/client"
ldid -S "$out/baseline"
ldid -S "$out/client"
ssh "$host" "mkdir -p $remote"
scp -O "$out/baseline" "$out/client" "$host:$remote/"
for mode in baseline client; do
    result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c $remote/$mode" 2>&1)
    [ "$result" = 'nil=0 empty=0 valid=2 element=two' ] || { printf 'FAIL %s: %s\n' "$mode" "$result" >&2; exit 1; }
    invalid=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'OMNIKIT_INVALID=1 $remote/$mode'" 2>&1)
    case "$invalid" in *'invalid element unexpectedly accepted'*) printf 'FAIL: invalid accepted %s\n' "$mode" >&2; exit 1 ;; esac
    case "$invalid" in *'NSArray element failed to match the Swift Array Element type'*|*'array element type mismatch'*) ;; *) printf 'FAIL %s invalid: %s\n' "$mode" "$invalid" >&2; exit 1 ;; esac
done
optional_base=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'OMNIKIT_OPTIONAL=1 $remote/baseline'" 2>&1)
case "$optional_base" in *'optional count=1 nil=true'*) ;; *) printf 'FAIL baseline optional: %s\n' "$optional_base" >&2; exit 1 ;; esac
optional_client=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'OMNIKIT_OPTIONAL=1 $remote/client'" 2>&1)
case "$optional_client" in *'optional count=1 nil=true'*) ;; *) printf 'FAIL: optional candidate mismatch: %s\n' "$optional_client" >&2; exit 1 ;; esac
for output in "$optional_base" "$optional_client"; do
    case "$output" in *'nested shape=inner-nil'*'nullableNull isNil=false'*'any isNSNull=true'*'mutableSnapshot=before'*) ;; *) printf 'FAIL: nested optional mismatch: %s\n' "$output" >&2; exit 1 ;; esac
done
echo 'PASS: unconditional optional bridge matches selected baseline' 
