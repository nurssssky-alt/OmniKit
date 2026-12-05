#!/bin/sh
set -eu
host=${1:-ipad}
build=/tmp/omnikit-dyld-probe-build
remote=/var/jb/tmp/omnikit-dyld-probe
make -C "$(dirname "$0")"
ssh "$host" "mkdir -p $remote/OmniKitProbe.framework"
scp -O "$build/probe" "$host:$remote/probe"
scp -O "$build/OmniKitProbe.framework/OmniKitProbe" "$host:$remote/OmniKitProbe.framework/OmniKitProbe"
ssh "$host" "PROBE_DIR=$remote /var/jb/bin/sh -s" <<'REMOTE'
set -u
baseline=$(/var/jb/usr/bin/su mobile -c "$PROBE_DIR/probe" 2>&1)
case "$baseline" in
    *'Library not loaded:'*OmniKitProbe.framework*) echo 'PASS: missing library rejected' ;;
    *) echo "FAIL: unexpected baseline error: $baseline"; exit 1 ;;
esac
output=$(/var/jb/usr/bin/su mobile -c "DYLD_FRAMEWORK_PATH=$PROBE_DIR $PROBE_DIR/probe" 2>&1)
status=$?
if [ "$status" -ne 0 ] || [ "$output" != 'OmniKit probe: 73' ]; then
    echo "FAIL: replacement library: $output"
    exit 1
fi
echo 'PASS: replacement library loaded for mobile'
REMOTE
