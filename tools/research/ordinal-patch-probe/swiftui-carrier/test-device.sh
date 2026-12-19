#!/bin/sh
# Run the SwiftUI identity-carrier probe against Claude on the iPad.
#
# Two runs, both with the packaged adapters inserted:
#   1. ordinal 0 baseline (no ordinal patch)
#   2. ordinal 66 (the import's existing value, an unchanged-entry control)
# Both insert the research-only libSwiftUI-carrier.dylib, which shares system
# SwiftUI's install name and exports _$s7SwiftUI23CoordinateSpaceProtocolMp.
# If dyld matches inserted images by install name, the SwiftUI import should
# bind to the carrier without any ordinal change and the failure should move
# to the next missing symbol.
#
# Usage: test-device.sh [ssh-host]     (default: ipad)
# Writes only /var/jb/tmp/ordtest on the device; never touches /var/containers
# or /var/jb/Library. Removes /var/jb/tmp/ordtest when finished.
set -eu
host=${1:-ipad}
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
out=${OUT:-/tmp/omnikit-ordinal-patch}
remote=/var/jb/tmp/ordtest
app=/var/containers/Bundle/Application/DF775A91-E862-4A80-8C4A-FC4DFBEFBDAE/Claude.app/Claude
packaged=${PACKAGED:-/tmp/pkgcompat/var/jb/Library/OmniKit}

sh "$here/build.sh" >/dev/null
sh "$root/build.sh" >/dev/null

ssh "$host" "mkdir -p $remote/all $remote/carrier"
scp -O "$out/spawnpatch" "$host:$remote/"
scp -O "$packaged"/*.dylib "$host:$remote/all/"
scp -O "$out/libSwiftUI-carrier.dylib" "$host:$remote/carrier/"
ssh "$host" "chmod 755 $remote/spawnpatch $remote/all/*.dylib $remote/carrier/*.dylib"

ssh "$host" 'bash -s' <<EOF
set -u
cd $remote
APP=$app
INS=$remote/all
CARRIER=$remote/carrier/libSwiftUI-carrier.dylib
LIBS="\$INS/libOmniKitSymbols.dylib:\$INS/libswiftObservation.dylib:\$INS/libswiftSynchronization.dylib:\$INS/libswift_errno.dylib:\$INS/libswift_stdio.dylib:\$INS/libswift_signal.dylib:\$INS/libOmniKitSwiftMetadata.dylib:\$INS/libOmniKitStaticArrays.dylib:\$INS/libOmniKitSwiftUI.dylib:\$CARRIER"
show() { grep -E "import #|patched|Symbol not found|Expected in|unknown library|exited|signal|did not find|task_resume" | head -8; }
echo '=== Claude ordinal 0 (baseline) with packaged inserts + SwiftUI carrier'
./spawnpatch "\$APP" '_\$ss20__StaticArrayStorageCN' 0 DYLD_INSERT_LIBRARIES="\$LIBS" 2>&1 | show
echo '=== Claude ordinal 66 (unchanged-entry control) with SwiftUI carrier'
./spawnpatch "\$APP" '_\$ss20__StaticArrayStorageCN' 66 DYLD_INSERT_LIBRARIES="\$LIBS" 2>&1 | show
EOF

echo '=== newest Claude crash reports after the runs'
ssh "$host" 'ls -t /var/mobile/Library/Logs/CrashReporter/Claude* | head -6; for f in $(ls -t /var/mobile/Library/Logs/CrashReporter/Claude* | head -6); do printf "%s: " "$f"; grep -o "\"termination\" : {[^}]*}" "$f" | head -1; echo; done'
