#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -- "$here/../../.." && pwd)
bridge="$root/Tweaks/Compatibility/Observation/Bridge.c"
source_dir=${OBSERVATION_SOURCE:-/tmp/omnikit-observation-upstream}
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
build=/tmp/omnikit-observation-build
remote=/var/jb/tmp/omnikit-observation-probe
mkdir -p "$build"
check() {
    actual=$(shasum -a 256 "$source_dir/$1" | awk '{print $1}')
    [ "$actual" = "$2" ] || { echo "Unexpected upstream file: $1"; exit 1; }
}
check Locking.swift a8d715f3208e48c9169fa6aeac149461167d5539d3a1d77921a5d6b57f7bfbfd
check Observable.swift 1d240e26b63b4b4a504f72e9071a9348c8f4b24fc45c9e733a866e15cd314016
check ObservationRegistrar.swift 86fe3ee416de1afcd12bc4790b7253d01084bfabb812b21dc87b7fddc7d23a31
check ObservationTracking.swift 9b100d4427dddfa6047e6a5f0af49db2ab46b3350f9ab993a4e860d6abfa2380
check ThreadLocal.swift f597674fe55b4ddc3d22a6cab27e25baffb06c7fbe403cd686af74be615a5757
python3 "$here/patch-locking.py" "$source_dir/Locking.swift" "$build/Locking.swift"
xcrun clang -DOMNIKIT_TEST_COUNTERS=1 -target arm64-apple-ios15.0 -isysroot "$sdk" -c "$bridge" -o "$build/Bridge.o"
xcrun swiftc -target arm64-apple-ios15.0 -sdk "$sdk" -module-name Observation -swift-version 5 -emit-library -emit-module -emit-module-path "$build/Observation.swiftmodule" -enable-library-evolution -Xlinker -install_name -Xlinker @rpath/libswiftObservation.dylib "$build/Locking.swift" "$source_dir/Observable.swift" "$source_dir/ObservationRegistrar.swift" "$source_dir/ObservationTracking.swift" "$source_dir/ThreadLocal.swift" "$build/Bridge.o" -o "$build/libswiftObservation.dylib" 2>"$build/warnings.log"
nm -gU "$build/libswiftObservation.dylib" | awk '{print $NF}' | sort > "$build/exports.txt"
missing=$(comm -23 "$here/expected-symbols.txt" "$build/exports.txt")
[ -z "$missing" ] || { printf 'Missing symbols:\n%s\n' "$missing"; exit 1; }
xcrun swiftc -target arm64-apple-ios15.0 -sdk "$sdk" -swift-version 5 -DOMNIKIT_TEST_COUNTERS -I "$build" -L "$build" -l swiftObservation "$here/test.swift" -o "$build/test" 2>>"$build/warnings.log"
ldid -S "$build/libswiftObservation.dylib"
ldid -S "$build/test"
ssh "$host" "mkdir -p $remote"
scp -O "$build/test" "$build/libswiftObservation.dylib" "$host:$remote/"
result=$(ssh "$host" "/var/jb/usr/bin/su mobile -c 'DYLD_LIBRARY_PATH=$remote $remote/test'")
printf '%s\n' "$result"
[ "$result" = 'PASS: properties, timing, nested, throw, TLS, concurrent registration and lock lifecycle' ]
echo "Compiler warnings: $build/warnings.log"
