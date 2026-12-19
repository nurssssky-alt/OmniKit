#!/bin/sh
# Run the ordinal-patch client controls on the iPad as root.
#
# Usage: test-client-device.sh [ssh-host]     (default: ipad)
# Writes only under /var/jb/tmp/ordtest on the device and /tmp/omnikit-ordinal-patch
# locally. Does not touch /var/containers or /var/jb/Library.
set -eu
host=${1:-ipad}
here=$(cd "$(dirname "$0")" && pwd)
out=${OUT:-/tmp/omnikit-ordinal-patch}
remote=/var/jb/tmp/ordtest

sh "$here/build.sh" >/dev/null
mkdir -p "$out/real"
cp /tmp/pkgcompat/var/jb/Library/OmniKit/libOmniKitStaticArrays.dylib "$out/real/"

ssh "$host" "mkdir -p $remote/real"
scp -O "$out/spawnpatch" "$out/client" "$out/client4" \
    "$out/libOmniKitStaticArrays.dylib" "$out/real/libOmniKitStaticArrays.dylib" \
    "$host:$remote/"
scp -O "$out/real/libOmniKitStaticArrays.dylib" "$host:$remote/real/"
ssh "$host" "chmod 755 $remote/spawnpatch $remote/client $remote/client4"

ssh "$host" 'bash -s' <<EOF
set -u
cd $remote
echo '=== client: no insert, unpatched ordinal'
./spawnpatch ./client '_\$ss20__StaticArrayStorageCN' 0 2>&1 | grep -E 'import #|Symbol not found|Expected in|exited|signal'
echo '=== client: insert provider, ordinal 4 (insertion is not ordinal-addressable)'
./spawnpatch ./client '_\$ss20__StaticArrayStorageCN' 4 \
    DYLD_INSERT_LIBRARIES=$remote/libOmniKitStaticArrays.dylib 2>&1 | \
    grep -E 'patched|Symbol not found|Expected in|unknown library|exited|signal'
echo '=== client4: provider is dependency 4, unpatched ordinal 1'
./spawnpatch ./client4 '_\$ss20__StaticArrayStorageCN' 0 \
    DYLD_LIBRARY_PATH=$remote/real 2>&1 | \
    grep -E 'import #|Symbol not found|Expected in|exited|signal'
echo '=== client4: patched ordinal 4 with the packaged provider'
./spawnpatch ./client4 '_\$ss20__StaticArrayStorageCN' 4 \
    DYLD_LIBRARY_PATH=$remote/real 2>&1 | \
    grep -E 'patched|static-storage-metadata|Symbol not found|Expected in|exited|signal'
EOF
