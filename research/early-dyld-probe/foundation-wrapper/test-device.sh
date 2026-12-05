#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
local_dir=/tmp/omnikit-foundation-wrapper
remote=/var/jb/tmp/omnikit-foundation-wrapper
make -C "$here"
ssh "$host" "mkdir -p $remote/override/Foundation.framework"
scp -O "$local_dir/probe" "$host:$remote/probe"
scp -O "$local_dir/override/Foundation.framework/Foundation" "$host:$remote/override/Foundation.framework/Foundation"
ssh "$host" "PROBE_DIR=$remote /var/jb/bin/sh -s" <<'REMOTE'
set -u
result=$(DYLD_FRAMEWORK_PATH="$PROBE_DIR/override" "$PROBE_DIR/probe" 2>&1)
case "$result" in
    *'Symbol not found: _omnikit_foundation_probe'*'Expected in:'*'/System/Library/Frameworks/Foundation.framework/Foundation'*)
        echo 'PASS: cached Foundation remains the symbol provider' ;;
    *) echo "FAIL: unexpected Foundation result: $result"; exit 1 ;;
esac
REMOTE
