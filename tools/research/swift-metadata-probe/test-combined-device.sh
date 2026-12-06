#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-swift-redirection
symbol=/tmp/omnikit-symbol-probe
remote=/var/jb/tmp/omnikit-swift-combined
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
make -C "$here" OUT="$out" all
make -C "$here/../early-dyld-probe/symbol" OUT="$symbol" insert-image
xcrun clang -target arm64-apple-ios16.0 -isysroot "$sdk" -Dmain=metadata_probe_main -c "$here/client.c" -o "$out/metadata-client.o"
xcrun clang -target arm64-apple-ios16.0 -isysroot "$sdk" "$here/combined-client.c" "$out/metadata-client.o" "$symbol/insert-image/Symbols" -L"$sdk/usr/lib/swift" -lswiftCore -o "$out/client-system"
ldid -S "$out/client-system"
cp "$out/client-system" "$out/combined-baseline"
python3 "$here/redirect-client-fixture.py" "$out/client-system"
xcrun dyld_info -imports "$out/client-system" | grep -q '_swift_getTypeByMangledNameInContext2  (from libOmniKitMetadataProbe)'
xcrun dyld_info -linked_dylibs "$out/client-system" | grep -q '/System/Library/Frameworks/Symbols.framework/Symbols'
ldid -S "$out/client-system"
ssh "$host" "mkdir -p $remote"
scp -O "$out/combined-baseline" "$out/client-system" "$out/libOmniKitMetadataProbe.dylib" "$symbol/insert-image/Symbols" "$host:$remote/"
ssh "$host" "PROBE_DIR=$remote /var/jb/bin/sh -s" <<'REMOTE'
set -u
baseline=$(/var/jb/usr/bin/su mobile -c "DYLD_INSERT_LIBRARIES=$PROBE_DIR/Symbols:$PROBE_DIR/libOmniKitMetadataProbe.dylib $PROBE_DIR/combined-baseline" 2>&1)
case "$baseline" in *'Symbol not found: _swift_getTypeByMangledNameInContext2'*) ;; *) printf 'FAIL baseline: %s\n' "$baseline" >&2; exit 1 ;; esac
result=$(/var/jb/usr/bin/su mobile -c "DYLD_INSERT_LIBRARIES=$PROBE_DIR/Symbols:$PROBE_DIR/libOmniKitMetadataProbe.dylib $PROBE_DIR/client-system" 2>&1)
case "$result" in *'PASS: primitive, concrete generic, optional and invalid metadata lookups match'*'PASS: missing framework and redirected metadata coexist'*) ;; *) printf 'FAIL combined: %s\n' "$result" >&2; exit 1 ;; esac
echo 'PASS: both preloaded images and redirected metadata work together'
REMOTE
