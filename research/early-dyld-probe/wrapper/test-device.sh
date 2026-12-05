#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
local_dir=/tmp/omnikit-wrapper-probe
remote=/var/jb/tmp/omnikit-wrapper-probe
make -C "$here"
ssh "$host" "mkdir -p $remote/old $remote/new $remote/wrapper"
scp -O "$local_dir/probe" "$host:$remote/probe"
scp -O "$local_dir/old/libOmniKitAPI.dylib" "$host:$remote/old/"
scp -O "$local_dir/new/libOmniKitAPI.dylib" "$host:$remote/new/"
scp -O "$local_dir/wrapper/libOmniKitAPI.dylib" "$local_dir/wrapper/libOmniKitOriginal.dylib" "$host:$remote/wrapper/"
ssh "$host" "PROBE_DIR=$remote /var/jb/bin/sh -s" <<'REMOTE'
set -u
positive=$(DYLD_LIBRARY_PATH="$PROBE_DIR/new" "$PROBE_DIR/probe" 2>&1)
[ "$positive" = 'wrapper probe: 73 1' ] || { echo "FAIL: new library: $positive"; exit 1; }
missing=$(DYLD_LIBRARY_PATH="$PROBE_DIR/old" "$PROBE_DIR/probe" 2>&1)
case "$missing" in
    *'Symbol not found: _omnikit_new'*) echo 'PASS: old library rejects new symbol' ;;
    *) echo "FAIL: unexpected old library result: $missing"; exit 1 ;;
esac
wrapped=$(DYLD_LIBRARY_PATH="$PROBE_DIR/wrapper" "$PROBE_DIR/probe" 2>&1)
[ "$wrapped" = 'wrapper probe: 73 1' ] || { echo "FAIL: wrapper: $wrapped"; exit 1; }
echo 'PASS: wrapper provides new symbol and reexports old symbol'
REMOTE
