#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
local_dir=/tmp/omnikit-foundation-direct
remote=/var/jb/tmp/omnikit-foundation-direct
make -C "$here" OUT="$local_dir" all versioned
ssh "$host" "mkdir -p $remote/override $remote/versioned"
scp -O "$local_dir/probe" "$local_dir/override/Foundation.framework/Foundation" "$host:$remote/override/"
scp -O "$local_dir/versioned-probe" "$local_dir/versioned/Foundation.framework/Foundation" "$host:$remote/versioned/"
ssh "$host" "PROBE_DIR=$remote /var/jb/bin/sh -s" <<'REMOTE'
set -u
result=$(DYLD_INSERT_LIBRARIES="$PROBE_DIR/versioned/Foundation" "$PROBE_DIR/versioned/versioned-probe" 2>&1) || { echo "FAIL: marker-only probe: $result"; exit 1; }
[ "$result" = 'versioned probe: 73' ] || { echo "FAIL: unexpected marker-only output: $result"; exit 1; }
result=$(DYLD_INSERT_LIBRARIES="$PROBE_DIR/override/Foundation" "$PROBE_DIR/override/probe" 2>&1)
case "$result" in
    *'Symbol not found: _NSClassFromString'*'Expected in:'*'/override/Foundation'*)
        echo 'PASS: direct image provides marker but wrapper fails to forward an existing Foundation export' ;;
    *) echo "FAIL: unexpected wrapper result: $result"; exit 1 ;;
esac
REMOTE
