#!/bin/sh
set -eu
host=${1:-ipad}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
local_dir=/tmp/omnikit-foundation-direct
remote=/var/jb/tmp/omnikit-foundation-direct
make -C "$here" OUT="$local_dir" all versioned
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
xcrun clang -target arm64-apple-ios15.0 -isysroot "$sdk" "$here/dlopen-main.c" "$local_dir/versioned/Foundation.framework/Foundation" -o "$local_dir/dlopen-probe"
ldid -S "$local_dir/dlopen-probe"
ssh "$host" "mkdir -p $remote/override $remote/versioned"
scp -O "$local_dir/probe" "$local_dir/override/Foundation.framework/Foundation" "$host:$remote/override/"
scp -O "$local_dir/versioned-probe" "$local_dir/dlopen-probe" "$local_dir/versioned/Foundation.framework/Foundation" "$host:$remote/versioned/"
ssh "$host" "PROBE_DIR=$remote /var/jb/bin/sh -s" <<'REMOTE'
set -u
result=$(DYLD_INSERT_LIBRARIES="$PROBE_DIR/versioned/Foundation" "$PROBE_DIR/versioned/versioned-probe" 2>&1) || { echo "FAIL: marker-only probe: $result"; exit 1; }
[ "$result" = 'versioned probe: 73' ] || { echo "FAIL: unexpected marker-only output: $result"; exit 1; }
result=$(DYLD_INSERT_LIBRARIES="$PROBE_DIR/versioned/Foundation" "$PROBE_DIR/versioned/dlopen-probe" 2>&1) || { echo "FAIL: dlopen probe: $result"; exit 1; }
case "$result" in
    *'marker=1 system=0 marker-provider='*'/versioned/Foundation') ;;
    *) echo "FAIL: unexpected dlopen provider: $result"; exit 1 ;;
esac
result=$(DYLD_INSERT_LIBRARIES="$PROBE_DIR/override/Foundation" "$PROBE_DIR/override/probe" 2>&1)
case "$result" in
    *'Symbol not found: _NSClassFromString'*'Expected in:'*'/override/Foundation'*)
        echo 'PASS: direct image provides marker but wrapper fails to forward an existing Foundation export' ;;
    *) echo "FAIL: unexpected wrapper result: $result"; exit 1 ;;
esac
REMOTE
