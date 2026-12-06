#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-array-sequence
remote=/var/jb/tmp/omnikit-array-sequence
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
old_sdk=${OLD_SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
mkdir -p "$out"
xcrun swiftc -O -D ARRAY_APPEND -target arm64-apple-ios18.0 -sdk "$sdk" -emit-ir "$here/../static-array-probe/materializing-cases.swift" -o "$out/original.ll"
python3 - "$out/original.ll" "$out/client.ll" <<'PY'
import pathlib, sys
s = pathlib.Path(sys.argv[1]).read_text()
mapping = {
    '$sSa034_makeUniqueAndReserveCapacityIfNotB0yyFyXl_Ts5': 'omnikit_make_unique',
    '$sSa16_createNewBuffer14bufferIsUnique15minimumCapacity13growForAppendySb_SiSbtFyXl_Ts5': 'omnikit_create_buffer',
    '$sSa37_appendElementAssumeUniqueAndCapacity_03newB0ySi_xntFyXl_Ts5': 'omnikit_append_element',
    '$ss12_ArrayBufferV19_getElementSlowPathyyXlSiFyXl_Ts5': 'omnikit_array_slow_path',
    '$ss20__StaticArrayStorageCN': '$ss19__EmptyArrayStorageCN',
    '$sSa10FoundationE19_bridgeToObjectiveCSo7NSArrayCyF': 'omnikit_bridge',
}
for old, new in mapping.items():
    if old not in s:
        raise SystemExit('missing expected fixture import ' + old)
    s = s.replace(old, new)
pathlib.Path(sys.argv[2]).write_text(s)
PY
xcrun clang -target arm64-apple-ios18.0 -isysroot "$sdk" -c "$out/client.ll" -o "$out/client.o"
xcrun swiftc -O -parse-as-library -target arm64-apple-ios15.0 -sdk "$old_sdk" -c "$here/adapter.swift" -o "$out/array.o"
xcrun swiftc -O -parse-as-library -target arm64-apple-ios18.0 -sdk "$sdk" -c "$here/../static-array-probe/materializing-bridge.swift" -o "$out/bridge.o"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$old_sdk" -c "$here/../swift-metadata-probe/adapter.c" -o "$out/metadata.o"
xcrun clang -target arm64-apple-ios15.0 -isysroot "$old_sdk" -c "$here/slow-path.c" -o "$out/slow.o"
xcrun swiftc -O -parse-as-library -target arm64-apple-ios15.0 -sdk "$old_sdk" -c "$here/slow-path-metadata.swift" -o "$out/slow-metadata.o"
xcrun swiftc -target arm64-apple-ios18.0 -sdk "$sdk" "$out/slow.o" "$out/slow-metadata.o" "$out/client.o" "$out/array.o" "$out/bridge.o" "$out/metadata.o" -o "$out/client"
ldid -S "$out/client"
ssh "$host" "mkdir -p $remote"
scp -O "$out/client" "$host:$remote/"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c $remote/client" 2>&1)
case "$result" in *'slow-path reached'*) ;; *) printf 'FAIL: slow path not reached: %s\n' "$result" >&2; exit 1 ;; esac
case "$result" in *'PASS: String Int object empty and copy-on-write bridge cases'*) ;; *) printf 'FAIL: %s\n' "$result" >&2; exit 1 ;; esac
bounds=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'OMNIKIT_TEST_BOUNDS=1 $remote/client'" 2>&1)
case "$bounds" in *'out-of-bounds access unexpectedly returned'*) printf 'FAIL: bounds access returned\n' >&2; exit 1 ;; esac
case "$bounds" in *'NSRangeException'*'index 3 beyond bounds'*|*'Fatal error: Index out of range'*|*'Fatal error: Array index out of range'*) ;; *) printf 'FAIL: unexpected bounds result: %s\n' "$bounds" >&2; exit 1 ;; esac
echo 'PASS: fixture append sequence, bridge and bounds control' 
