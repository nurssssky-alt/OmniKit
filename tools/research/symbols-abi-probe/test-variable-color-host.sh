#!/bin/sh
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -- "$here/../../.." && pwd)
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT

echo 'Running contract against the macOS Symbols framework'
xcrun swiftc "$here/variable-color-contract.swift" -o "$work/native"
"$work/native"

echo 'Running the same contract against the OmniKit adapter'
xcrun swiftc -module-name Symbols -swift-version 5 -enable-library-evolution \
    -emit-module -emit-module-path "$work/Symbols.swiftmodule" -emit-library \
    -Xlinker -install_name -Xlinker @rpath/libSymbols.dylib \
    "$root/Tweaks/Compatibility/Symbols/Symbols.swift" -o "$work/libSymbols.dylib"
xcrun swiftc -I "$work" -L "$work" -lSymbols \
    -Xlinker -rpath -Xlinker @executable_path \
    "$here/variable-color-contract.swift" -o "$work/adapter"
"$work/adapter"
