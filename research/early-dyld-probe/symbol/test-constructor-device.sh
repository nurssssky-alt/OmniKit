#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
local_dir=/tmp/omnikit-symbol-probe
remote=/var/jb/tmp/omnikit-symbol-probe
make -C "$here" constructor
ssh "$host" "mkdir -p $remote/old $remote/new"
scp -O "$local_dir/probe" "$local_dir/constructor.dylib" "$host:$remote/"
scp -O "$local_dir/old/libOmniKitAPI.dylib" "$host:$remote/old/"
scp -O "$local_dir/new/libOmniKitAPI.dylib" "$host:$remote/new/"
ssh "$host" "PROBE_DIR=$remote /var/jb/bin/sh -s" <<'REMOTE'
set -u
marker="$PROBE_DIR/constructor-ran"
if [ -e "$marker" ]; then /var/jb/usr/bin/unlink "$marker"; fi
positive=$(DYLD_LIBRARY_PATH="$PROBE_DIR/new" DYLD_INSERT_LIBRARIES="$PROBE_DIR/constructor.dylib" "$PROBE_DIR/probe" 2>&1)
[ "$positive" = 'symbol probe: 73' ] && [ "$(cat "$marker")" = ran ] || { echo "FAIL: constructor positive control: $positive"; exit 1; }
/var/jb/usr/bin/unlink "$marker"
negative=$(DYLD_LIBRARY_PATH="$PROBE_DIR/old" DYLD_INSERT_LIBRARIES="$PROBE_DIR/constructor.dylib" "$PROBE_DIR/probe" 2>&1)
case "$negative" in
    *'Symbol not found: _omnikit_new'*) ;;
    *) echo "FAIL: unexpected missing symbol result: $negative"; exit 1 ;;
esac
[ ! -e "$marker" ] || { echo 'FAIL: constructor unexpectedly ran'; /var/jb/usr/bin/unlink "$marker"; exit 1; }
echo 'PASS: constructor runs for resolved graph, not before missing-symbol failure'
REMOTE
