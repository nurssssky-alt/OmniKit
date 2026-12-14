#!/usr/bin/env bash
# Static two-module control. No app installation or SDK symbol substitution.
# Xcode: bash check-opaque.sh (select the iPhoneOS SDK, not a simulator).
# Linux: set SWIFTC, SWIFT_RESOURCE_DIR, SDKROOT and NM=llvm-nm.
# Swift 5.8 / iPhoneOS16.5.sdk / arm64, deployment target 16.0:
# the caller imports both probeChange and its FQOMQ opaque result descriptor.
# This does not compare Apple ABI, execute metadata access, or test a linked app.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
flags=(-sdk "${SDKROOT:-$(xcrun --sdk iphoneos --show-sdk-path)}" -target arm64-apple-ios16.0 -parse-as-library -Onone)
if [[ -n ${SWIFT_RESOURCE_DIR:-} ]]; then flags+=(-resource-dir "$SWIFT_RESOURCE_DIR"); fi
compile() { "${SWIFTC:-swiftc}" "${flags[@]}" "$@"; }
if [[ ${OD_INITIAL:-0} == 1 ]]; then
    flags+=(-D OD_INITIAL)
    cp "$here/Provider.swift" .
else
    cat > Provider.swift <<'SWIFT'
import SwiftUI

public extension View {
    func probeChange<Value: Equatable>(_ value: Value, action: @escaping (Value, Value) -> Void) -> some View {
        modifier(TwoValueOnChange(value: value, initial: true, action: action))
    }
}
SWIFT
fi
cat > Client.swift <<'SWIFT'
import SwiftUI
import ProbeProvider

private func metadata<V: View>(_ view: V) -> Any.Type { V.self }
@main struct Client {
    @MainActor static func main() {
        #if OD_INITIAL
        let first = metadata(Text("Probe").probeChange(of: 1, initial: true) { _, _ in })
        let second = metadata(Text("Again").probeChange(of: 2, initial: false) { _, _ in })
        let different = metadata(Text("Probe").probeChange(of: "a", initial: true) { _, _ in })
        #else
        let first = metadata(Text("Probe").probeChange(1) { _, _ in })
        let second = metadata(Text("Again").probeChange(2) { _, _ in })
        let different = metadata(Text("Probe").probeChange("a") { _, _ in })
        #endif
        precondition(first == second && first != different)
        print("PASS: probeChange opaque metadata identity")
    }
}
SWIFT
compile -module-name ProbeProvider -enable-library-evolution -whole-module-optimization -emit-module -emit-object "$here/TwoValueOnChange.swift" Provider.swift -o Provider.o
compile -I . -emit-object Client.swift -o Client.o
"${NM:-nm}" -u Client.o > imports
"${NM:-nm}" -g Provider.o > exports
for suffix in F QOMQ; do
    symbol=$(awk -v suffix="$suffix" '/ProbeProvider.*probeChange/ && $NF ~ (suffix "$") {print $NF}' imports)
    [[ -n $symbol ]] || { cat imports >&2; exit 1; }
    if [[ ${OD_INITIAL:-0} == 1 ]]; then
        tail='2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lF'
        if [[ $suffix == QOMQ ]]; then tail+=QOMQ; fi
        [[ $symbol == *"probeChange$tail" ]] || { echo "Unexpected signature: $symbol" >&2; exit 1; }
        grep -Fq "8onChange$tail\"" "$here/../../../docs/research/claude-ios16-imports-2026-12-06.json"
    fi
    awk -v sym="$symbol" '$NF == sym && $(NF-1) != "U" {found=1} END {exit !found}' exports
    echo "Matched $symbol"
done
if grep -Eq 'TwoValueOnChange|onReceive|onChange' imports; then exit 1; fi
echo 'PASS: separate client references provider function and opaque descriptor'
if [[ -n ${OPAQUE_OUT:-} ]]; then
    [[ $OPAQUE_OUT = /* ]]
    if [[ -n ${LD64_LLD:-} ]]; then
        # When ignoring Mach-O autolink directives, resolve every requested overlay.
        overlays=()
        "${NM:-nm}" -u Provider.o Client.o > undefined
        sed -n 's/^.*__swift_FORCE_LOAD_\$_swift/-lswift/p' undefined | sort -u > overlays.txt
        while read -r lib; do overlays+=("$lib"); done < overlays.txt
        link() {
            "$LD64_LLD" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "${SDKROOT:?use iPhoneOS16.5.sdk}" \
                -L"$SDKROOT/usr/lib/swift" -ignore_auto_link "$@" -lswiftCore -lSystem -lobjc \
                -framework SwiftUI -framework Combine -framework Foundation -lswiftFoundation \
                -lswift_Concurrency "${overlays[@]}"
        }
        link -dylib -install_name @executable_path/libProbeProvider.dylib Provider.o -o libProbeProvider.dylib
        link Client.o libProbeProvider.dylib -o ProbeClient
        "${NM:-nm}" -um ProbeClient > bindings
        grep -E 'probeChange.*FQOMQ \(from libProbeProvider\)$' bindings
        grep -E 'probeChange.*F \(from libProbeProvider\)$' bindings
        grep -F '_swift_getOpaqueTypeConformance (from libswiftCore)' bindings
        if [[ ${OD_INITIAL:-0} == 1 ]]; then
            compile -D OD_PROVIDER -I . -emit-object "$here/Reference.swift" -o App.o
            "${NM:-nm}" -u App.o > app-undefined
            sed -n 's/^.*__swift_FORCE_LOAD_\$_swift/-lswift/p' app-undefined | sort -u > app-overlays.txt
            while read -r lib; do overlays+=("$lib"); done < app-overlays.txt
            mkdir Frameworks
            link -dylib -install_name @rpath/libProbeProvider.dylib Provider.o -o Frameworks/libProbeProvider.dylib
            link App.o Frameworks/libProbeProvider.dylib -rpath @executable_path/Frameworks -framework QuartzCore -framework UIKit -o ChangeProbe
            "${NM:-nm}" -um ChangeProbe > app-bindings
            grep -E 'probeChange.*FQOMQ \(from libProbeProvider\)$' app-bindings
            grep -E 'probeChange.*F \(from libProbeProvider\)$' app-bindings
            if grep -E '8onChange|9onReceive|TwoValueOnChange' app-bindings; then exit 1; fi
        fi
    fi
    mkdir "$OPAQUE_OUT"
    cp Client.o Provider.o "$OPAQUE_OUT/"
    if [[ -n ${LD64_LLD:-} ]]; then
        cp ProbeClient libProbeProvider.dylib bindings "$OPAQUE_OUT/"
        if [[ ${OD_INITIAL:-0} == 1 ]]; then
            app="$OPAQUE_OUT/ChangeProbe.app"
            mkdir "$app"
            cp app-bindings "$OPAQUE_OUT/"
            cp -R Frameworks ChangeProbe "$app/"
            cp "$here/Info.plist" "$app/"
        fi
    fi
fi
