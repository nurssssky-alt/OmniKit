#!/usr/bin/env bash
# Run only owned clients as mobile in a fresh temporary directory.
set -euo pipefail
export LC_ALL=C
options=()
prebuilt=
if [[ ${1:-} == --prebuilt ]]; then
    prebuilt=1
    shift
fi
if [[ ${1:-} == --static-arrays ]]; then
    options+=(--static-arrays)
    shift
fi
if [ "$#" -ne 2 ]; then
    echo "Usage: $0 [--static-arrays] package.deb sdk-clients-directory" >&2
    echo "       $0 --prebuilt [--static-arrays] stage sdk-clients-directory" >&2
    exit 2
fi
here=$(cd "$(dirname "$0")" && pwd)
clients=$2
work=$(mktemp -d)
remote=
ssh_options=(-o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=8)
tablet() { ssh -T "${ssh_options[@]}" ipad "$@"; }
mobile() { tablet "/var/jb/usr/bin/su mobile -c 'cd $remote && $1'"; }
# su on the test tablet sometimes exits zero after its child aborts.
run_checked() {
    if ! mobile "$1 && echo OMNIKIT_CLIENT_EXITED" > "$work/result" 2>&1 ||
       [[ $(tail -n1 "$work/result") != OMNIKIT_CLIENT_EXITED ]]; then
        cat "$work/result" >&2
        echo "Client failed: $1" >&2
        return 1
    fi
    sed '$d' "$work/result"
}
cleanup() {
    rm -r "$work"
    if [[ $remote =~ ^/var/jb/tmp/omnikit-abi\.[a-zA-Z0-9]{8}$ ]]; then
        tablet "rm -r '$remote'"
    fi
}
trap cleanup EXIT

if [[ $prebuilt ]]; then
    # Stage only our fixed test clients and their dependencies.
    mkdir -p "$work/stage/Symbols.framework"
    names=(effects transition)
    libs=(libOmniKitSwiftMetadata.dylib libOmniKitSwiftUI.dylib)
    if (( ${#options[@]} )); then
        names+=(combined)
        libs+=(libOmniKitStaticArrays.dylib)
    fi
    for file in "${names[@]}" "${libs[@]}" Symbols.framework/Symbols; do
        cp -- "$1/$file" "$work/stage/$file"
    done
    (cd "$work/stage" && sha256sum "${names[@]}") > "$work/expected"
    diff -u "$1/clients.sha256" "$work/expected"
else
    bash "$here/link-sdk-clients.sh" "${options[@]}" "$1" "$clients" "$work/stage"
fi
[[ $(tablet 'uname -m') = iPad6,4 ]] || { echo 'Expected the test iPad' >&2; exit 1; }
if (( ${#options[@]} )) && [[ $(tablet 'sw_vers -productVersion') != 16.7.16 ]]; then
    echo 'Static storage has only been checked on iPadOS 16.7.16' >&2
    exit 1
fi
remote=$(tablet 'mktemp -d /var/jb/tmp/omnikit-abi.XXXXXXXX')
[[ $remote =~ ^/var/jb/tmp/omnikit-abi\.[a-zA-Z0-9]{8}$ ]] || exit 1
tablet "chmod 755 $remote"
scp -O -rq "${ssh_options[@]}" "$work/stage/"* "ipad:$remote/"
[ "$(mobile 'id -u')" = 501 ]
check_frozen() {
    run_checked "sha256sum ${names[*]}" > "$work/actual"
    diff -u "$work/expected" "$work/actual"
}
if [[ $prebuilt ]]; then
    check_frozen
    for name in "${names[@]}"; do
        mobile "./$name" > "$work/control" 2>&1 || true
        if ! grep -Fq 'Library not loaded: /System/Library/Frameworks/Symbols.framework/Symbols' "$work/control" ||
           grep -Eq 'entered |PASS:' "$work/control"; then
            cat "$work/control" >&2
            exit 1
        fi
        echo "PASS: $name requires missing system Symbols"
    done
    check_frozen
else
    # The device's su can return zero when its child aborts in dyld.
    mobile ./effects > "$work/control" 2>&1 || true
    if ! grep -Fq 'Library not loaded: /System/Library/Frameworks/Symbols.framework/Symbols' "$work/control" ||
       grep -Fq 'entered effects client' "$work/control"; then
        echo 'Unexpected result for the absent framework control' >&2
        cat "$work/control" >&2
        exit 1
    fi
    echo 'PASS: missing Symbols stops the control before main'
    run_checked ./effects.local > "$work/local-output"
    diff -u "$clients/native.txt" "$work/local-output"
    grep -Fxq 'PASS: effects client' "$work/local-output"
    echo 'PASS: locally linked Symbols matches the native reference without a loader override'
    run_checked ./context-lookup | tee "$work/context"
    grep -Fxq 'PASS: both context lookups keep their native and packaged providers' "$work/context"
    grep -Fxq 'PASS: primitive, concrete generic, optional and invalid metadata lookups match' "$work/context"
    run_checked ./opaque-lookup | tee "$work/opaque"
    grep -Fxq 'PASS: opaque and protocol lookups keep their native and packaged providers' "$work/opaque"
    grep -Fxq 'PASS: opaque metadata and state match' "$work/opaque"
fi
run_checked "DYLD_FRAMEWORK_PATH=$remote ./effects" > "$work/observed"
diff -u "$clients/native.txt" "$work/observed"
grep -Fxq 'PASS: effects client' "$work/observed"
echo 'PASS: packaged Symbols matches the native reference'
run_checked "DYLD_FRAMEWORK_PATH=$remote ./transition" | tee "$work/transitions"
grep -Fxq 'PASS: native SwiftUI identity and opacity for automatic, replace and magic' "$work/transitions"
if (( ${#options[@]} )); then
    if [[ ! $prebuilt ]]; then
        run_checked ./arrays16.system > "$work/native-array"
        grep -Fxq 'PASS: String Int object empty and copy-on-write bridge cases' "$work/native-array"
        for control in arrays17.system arrays.system; do
            mobile "./$control" > "$work/native-error" 2>&1 || true
            if ! grep -Fq 'Symbol not found: _swift_getTypeByMangledNameInContext2' "$work/native-error" ||
               grep -Fq 'PASS:' "$work/native-error"; then
                cat "$work/native-error" >&2
                exit 1
            fi
        done
        run_checked ./arrays17 > "$work/compat17"
        diff -u "$work/native-array" "$work/compat17"
        echo 'PASS: iOS 17 metadata adapter matches native iOS 16 array behavior'
        run_checked './control-layout Foundation'
        run_checked './storage-layout libOmniKitStaticArrays.dylib'
        echo 'PASS: link order selects the bridge while libswiftCore supplies the base class'
        run_checked ./arrays | tee "$work/ordinary"
        diff -u "$work/native-array" "$work/ordinary"
        grep -Fxq 'PASS: String Int object empty and copy-on-write bridge cases' "$work/ordinary"
        run_checked ./stress | tee "$work/stressed"
        grep -Fxq 'PASS: native conditional and unconditional NSArray bridges' "$work/stressed"
        grep -Fxq 'PASS: concurrent reads, copies, slices, round trips and object lifetime' "$work/stressed"
    fi
    run_checked "DYLD_FRAMEWORK_PATH=$remote ./combined" | tee "$work/integrated"
    grep -Fxq 'PASS: static array, Symbols and SwiftUI together' "$work/integrated"
fi
if [[ $prebuilt ]]; then
    check_frozen
    echo 'PASS: prebuilt client SHA-256 matches before and after both launches'
fi
