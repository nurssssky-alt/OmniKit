#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-static-array-bridge-diagnostic
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
mkdir -p "$out"
xcrun clang -target arm64-apple-ios15.0 -isysroot /Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk -c "$here/../swift-metadata-probe/adapter.c" -o "$out/adapter.o"
for mode in count index copy; do
    flag=''
    [ "$mode" = count ] || flag='-DINDEX'
    [ "$mode" = copy ] && flag='-DINDEX -DCOPY' 
    xcrun swiftc -O $flag -target arm64-apple-ios18.0 -sdk "$sdk" -emit-ir "$here/bridge-diagnostic.swift" -o "$out/$mode.ll"
    python3 - "$out/$mode.ll" "$out/$mode-alias.ll" <<'PY'
import pathlib, sys
s = pathlib.Path(sys.argv[1]).read_text()
old = '$ss20__StaticArrayStorageCN'
if old not in s:
    raise SystemExit('fixture did not emit static array metadata')
pathlib.Path(sys.argv[2]).write_text(s.replace(old, '$ss19__EmptyArrayStorageCN'))
PY
    xcrun clang -target arm64-apple-ios18.0 -isysroot "$sdk" -c "$out/$mode-alias.ll" -o "$out/$mode.o"
    xcrun swiftc -target arm64-apple-ios18.0 -sdk "$sdk" "$out/$mode.o" "$out/adapter.o" -o "$out/$mode"
    ldid -S "$out/$mode"
done
ssh "$host" 'mkdir -p /var/jb/tmp/omnikit-static-array-bridge-diagnostic'
scp -O "$out/count" "$out/index" "$out/copy" "$host:/var/jb/tmp/omnikit-static-array-bridge-diagnostic/"
count=$(ssh "$host" '/var/jb/usr/bin/su mobile -c /var/jb/tmp/omnikit-static-array-bridge-diagnostic/count' 2>&1)
case "$count" in *'swift-count=3'*'ns-count=3'*) ;; *) printf 'FAIL: count: %s\n' "$count" >&2; exit 1 ;; esac
index=$(ssh "$host" '/var/jb/usr/bin/su mobile -c /var/jb/tmp/omnikit-static-array-bridge-diagnostic/index' 2>&1)
case "$index" in *'swift-count=3'*'ns-count=3'*'Fatal error: Array index out of range'*) ;; *) printf 'FAIL: index: %s\n' "$index" >&2; exit 1 ;; esac
copy=$(ssh "$host" '/var/jb/usr/bin/su mobile -c /var/jb/tmp/omnikit-static-array-bridge-diagnostic/copy' 2>&1)
case "$copy" in *'swift-count=3'*'ns-count=3'*'ns-element=gamma'*) ;; *) printf 'FAIL: copy: %s\n' "$copy" >&2; exit 1 ;; esac
echo 'PASS: direct bridge access fails while an explicitly mutated copy succeeds'  
