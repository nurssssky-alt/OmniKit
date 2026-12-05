#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
local_dir=/tmp/omnikit-foundation-wrapper
remote=/var/jb/tmp/omnikit-foundation-wrapper
make -C "$here" versioned
ssh "$host" "mkdir -p $remote/versioned/Foundation.framework"
scp -O "$local_dir/versioned-probe" "$host:$remote/versioned-probe"
scp -O "$local_dir/versioned/Foundation.framework/Foundation" "$host:$remote/versioned/Foundation.framework/Foundation"
ssh "$host" "PROBE_DIR=$remote /var/jb/bin/sh -s" <<'REMOTE'
set -u
base=$(DYLD_FRAMEWORK_PATH="$PROBE_DIR/versioned" "$PROBE_DIR/versioned-probe" 2>&1)
case "$base" in
    *'Symbol not found: _omnikit_foundation_probe'*'Expected in:'*'/System/Library/Frameworks/Foundation.framework/Foundation'*)
        echo 'PASS: regular framework path uses system Foundation' ;;
    *) echo "FAIL: unexpected ordinary override result: $base"; exit 1 ;;
esac
versioned=$(DYLD_VERSIONED_FRAMEWORK_PATH="$PROBE_DIR/versioned" "$PROBE_DIR/versioned-probe" 2>&1)
case "$versioned" in
    *'Symbol not found: _omnikit_foundation_probe'*'Expected in:'*'<no uuid> unknown'*)
        echo 'PASS: tested versioned override still does not resolve the marker' ;;
    *) echo "FAIL: unexpected versioned override result: $versioned"; exit 1 ;;
esac
REMOTE
