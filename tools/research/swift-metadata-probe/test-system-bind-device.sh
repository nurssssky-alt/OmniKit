#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=${OUT:-/tmp/omnikit-swift-metadata-probe}
remote=/var/jb/tmp/omnikit-swift-metadata-probe
make -C "$here" OUT="$out" all system-client
xcrun llvm-objdump --macho --bind "$out/client-system" | grep -q 'libswiftCore.*_swift_getTypeByMangledNameInContext2'
ssh "$host" "mkdir -p $remote"
scp -O "$out/client-system" "$out/libOmniKitMetadataProbe.dylib" "$host:$remote/"
ssh "$host" "PROBE_DIR=$remote /var/jb/bin/sh -s" <<'REMOTE'
set -u
for mode in baseline inserted flat; do
    if [ "$mode" = flat ]; then
        output=$(DYLD_FORCE_FLAT_NAMESPACE=1 DYLD_INSERT_LIBRARIES="$PROBE_DIR/libOmniKitMetadataProbe.dylib" "$PROBE_DIR/client-system" 2>&1)
        status=$?
    elif [ "$mode" = inserted ]; then
        output=$(DYLD_INSERT_LIBRARIES="$PROBE_DIR/libOmniKitMetadataProbe.dylib" "$PROBE_DIR/client-system" 2>&1)
        status=$?
    else
        output=$("$PROBE_DIR/client-system" 2>&1)
        status=$?
    fi
    if [ "$status" -eq 0 ]; then
        echo "$mode: client launched"
    elif printf '%s' "$output" | grep -q 'Symbol not found: _swift_getTypeByMangledNameInContext2'; then
        echo "$mode: required libswiftCore symbol unresolved"
    else
        echo "$mode: unexpected result" >&2
        exit 1
    fi
done
REMOTE
