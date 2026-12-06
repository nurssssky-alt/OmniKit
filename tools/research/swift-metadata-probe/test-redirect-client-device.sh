#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=/tmp/omnikit-swift-redirection
remote=/var/jb/tmp/omnikit-swift-redirection
make -C "$here" OUT="$out" all system-client
cp "$out/client-system" "$out/baseline"
python3 "$here/redirect-client-fixture.py" "$out/client-system"
xcrun dyld_info -imports "$out/client-system" | grep -q '_swift_getTypeByMangledNameInContext2  (from libOmniKitMetadataProbe)'
xcrun dyld_info -imports "$out/client-system" | grep -q '_swift_getTypeByMangledNameInContext  (from libswiftCore)'
ldid -S "$out/client-system"
ssh "$host" "mkdir -p $remote"
scp -O "$out/baseline" "$out/client-system" "$out/libOmniKitMetadataProbe.dylib" "$host:$remote/"
ssh "$host" "PROBE_DIR=$remote /var/jb/bin/sh -s" <<'REMOTE'
set -u
baseline=$(/var/jb/usr/bin/su mobile -c "DYLD_INSERT_LIBRARIES=$PROBE_DIR/libOmniKitMetadataProbe.dylib $PROBE_DIR/baseline" 2>&1)
case "$baseline" in *'Symbol not found: _swift_getTypeByMangledNameInContext2'*) ;; *) echo "FAIL: unexpected baseline: $baseline"; exit 1 ;; esac
result=$(/var/jb/usr/bin/su mobile -c "DYLD_INSERT_LIBRARIES=$PROBE_DIR/libOmniKitMetadataProbe.dylib $PROBE_DIR/client-system" 2>&1)
[ "$result" = 'PASS: primitive, concrete generic, optional and invalid metadata lookups match' ] || { echo "FAIL: $result"; exit 1; }
echo 'PASS: redirected Swift imports and original runtime imports coexist'
REMOTE
