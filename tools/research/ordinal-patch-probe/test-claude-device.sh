#!/bin/sh
# Apply the ordinal patch to Claude on the iPad and read the resulting crash
# reports. Writes only /var/jb/tmp/ordtest on the device; never touches
# /var/containers or /var/jb/Library.
#
# Usage: test-claude-device.sh [ssh-host]     (default: ipad)
set -eu
host=${1:-ipad}
here=$(cd "$(dirname "$0")" && pwd)
out=${OUT:-/tmp/omnikit-ordinal-patch}
remote=/var/jb/tmp/ordtest
app=/var/containers/Bundle/Application/DF775A91-E862-4A80-8C4A-FC4DFBEFBDAE/Claude.app/Claude
packaged=${PACKAGED:-/tmp/pkgcompat/var/jb/Library/OmniKit}

sh "$here/build.sh" >/dev/null
ssh "$host" "mkdir -p $remote/all $remote/combined"
scp -O "$out/spawnpatch" "$host:$remote/"
scp -O "$packaged"/*.dylib "$host:$remote/all/"
scp -O "$out/combined/libswiftObservation.dylib" "$out/combined/obs-real.dylib" \
    "$host:$remote/combined/"
ssh "$host" "chmod 755 $remote/spawnpatch $remote/all/*.dylib $remote/combined/*"

ssh "$host" 'bash -s' <<EOF
set -u
cd $remote
APP=$app
INS=$remote/all
COMB=$remote/combined
LIBS="\$INS/libOmniKitSymbols.dylib:\$INS/libswiftObservation.dylib:\$INS/libswiftSynchronization.dylib:\$INS/libswift_errno.dylib:\$INS/libswift_stdio.dylib:\$INS/libswift_signal.dylib:\$INS/libOmniKitSwiftMetadata.dylib:\$INS/libOmniKitStaticArrays.dylib:\$INS/libOmniKitSwiftUI.dylib"
show() { grep -E "patched|Symbol not found|Expected in|unknown library|exited|signal|did not find" | head -4; }
echo '=== Claude ordinal 0 (baseline, packaged inserts)'
./spawnpatch "\$APP" '_\$ss20__StaticArrayStorageCN' 0 DYLD_INSERT_LIBRARIES="\$LIBS" 2>&1 | show
for ord in 117 118 119 120 121 122 123 124 125 67 100 104 114 115 116; do
    echo "=== Claude ordinal \$ord (packaged inserts)"
    ./spawnpatch "\$APP" '_\$ss20__StaticArrayStorageCN' \$ord \
        DYLD_INSERT_LIBRARIES="\$LIBS" 2>&1 | show
done
COMB_LIBS="\$INS/libOmniKitSymbols.dylib:\$COMB/libswiftObservation.dylib:\$COMB/obs-real.dylib:\$INS/libswiftSynchronization.dylib:\$INS/libswift_errno.dylib:\$INS/libswift_stdio.dylib:\$INS/libswift_signal.dylib:\$INS/libOmniKitSwiftMetadata.dylib:\$INS/libOmniKitStaticArrays.dylib:\$INS/libOmniKitSwiftUI.dylib"
echo '=== Claude ordinal 0 with the combined Observation carrier'
./spawnpatch "\$APP" '_\$ss20__StaticArrayStorageCN' 0 \
    DYLD_INSERT_LIBRARIES="\$COMB_LIBS" DYLD_LIBRARY_PATH="\$COMB:\$INS" 2>&1 | show
echo '=== Claude ordinal 100 with the combined Observation carrier'
./spawnpatch "\$APP" '_\$ss20__StaticArrayStorageCN' 100 \
    DYLD_INSERT_LIBRARIES="\$COMB_LIBS" DYLD_LIBRARY_PATH="\$COMB:\$INS" 2>&1 | show
EOF
