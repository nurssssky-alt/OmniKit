#!/bin/sh
# Cross-compile an owned Swift fixture and inspect its iOS arm64 bind layout.
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
sdk=${SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}
work=$(mktemp -d "${TMPDIR:-/tmp}/omnikit-ios-arm64-linkage.XXXXXX")
trap 'rm -rf "$work"' EXIT

if ! xcrun swiftc -O -target arm64-apple-ios18.0 -sdk "$sdk" \
    "$here/client.swift" -o "$work/client" >"$work/build.log" 2>&1; then
    cat "$work/build.log" >&2
    exit 1
fi
xcrun vtool -show-build "$work/client" > "$work/build-version.txt"
xcrun dyld_info -imports "$work/client" > "$work/imports.txt"
xcrun dyld_info -fixups "$work/client" > "$work/fixups.txt"
xcrun dyld_info -linked_dylibs "$work/client" > "$work/libraries.txt"

python3 - "$work" <<'PY'
from pathlib import Path
import sys

root = Path(sys.argv[1])
build = (root / "build-version.txt").read_text()
imports = (root / "imports.txt").read_text()
fixups = (root / "fixups.txt").read_text()
libraries = (root / "libraries.txt").read_text()

if "platform IOS" not in build or "minos 18.0" not in build:
    raise SystemExit("FAIL: output is not an iOS 18.0 platform binary")
if "_$sSa10FoundationE19_bridgeToObjectiveCSo7NSArrayCyF  (from Foundation)" not in imports:
    raise SystemExit("FAIL: Foundation bridge import/provider changed")
if "_$ss20__StaticArrayStorageCN  (from libswiftCore)" not in imports:
    raise SystemExit("FAIL: static storage import/provider changed")
if "bind  libswiftCore/_$ss20__StaticArrayStorageCN" not in fixups:
    raise SystemExit("FAIL: static storage fixup does not target libswiftCore")

paths = [line.split()[-1] for line in libraries.splitlines()
         if line.split() and line.split()[-1].startswith("/")]
try:
    ordinal = paths.index("/usr/lib/swift/libswiftCore.dylib") + 1
except ValueError:
    raise SystemExit("FAIL: libswiftCore is absent from linked dylib list")
print(f"PASS: iOS arm64 fixture; __StaticArrayStorage provider ordinal {ordinal}; Foundation bridge remains separately bound")
PY

if grep -q 'incompatible-sysroot' "$work/build.log"; then
    echo "NOTE: clang emitted its incompatible-sysroot warning; vtool verified LC_BUILD_VERSION is iOS 18.0."
fi
