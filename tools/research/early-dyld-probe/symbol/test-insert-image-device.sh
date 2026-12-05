#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
local_dir=/tmp/omnikit-symbol-probe/insert-image
remote=/var/jb/tmp/omnikit-symbol-probe/insert-image
make -C "$here" insert-image
ssh "$host" "mkdir -p $remote"
scp -O "$local_dir/client" "$local_dir/Symbols" "$host:$remote/"
ssh "$host" "PROBE_DIR=$remote /var/jb/bin/sh -s" <<'REMOTE'
set -u
if baseline=$("$PROBE_DIR/client" 2>&1); then
    echo "FAIL: missing dependency unexpectedly launched: $baseline"
    exit 1
fi
case "$baseline" in
    *'Symbols.framework/Symbols'*) ;;
    *) echo "FAIL: unexpected baseline: $baseline"; exit 1 ;;
esac
result=$(DYLD_INSERT_LIBRARIES="$PROBE_DIR/Symbols" "$PROBE_DIR/client" 2>&1)
[ "$result" = 'insert-image probe: 73' ] || { echo "FAIL: injected image did not satisfy dependency: $result"; exit 1; }
echo 'PASS: preloaded image with Symbols install name satisfied the missing required dependency before binding'
REMOTE
