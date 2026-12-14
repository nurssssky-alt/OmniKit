#!/usr/bin/env bash
#
# build-matrix.sh — cross-compile matrix.swift for iOS 16.0 / 17.0 / 18.0 at
# -Onone and -O, emit arm64 Mach-O objects, and write a JSON summary.
#
# Usage:
#   ./build-matrix.sh <output-dir>
#
# Reads these environment variables (all optional; sensible defaults are used):
#   SWIFTC            path to swiftc   (default: ~/.cache/omnikit-swift/linux/iphone/bin/swiftc)
#   SWIFT_RESOURCE_DIR path to the swift resource dir
#                      (default: the iphone-side swift dir next to SWIFTC)
#   SDKROOT           path to the iPhoneOS SDK (default: ~/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk)
#   LLVM_NM / LLVM_OBJDUMP  overrides for the binutils names
#                      (default: /usr/bin/llvm-nm, /usr/bin/llvm-objdump)
#   LD_LIBRARY_PATH    extra dirs for swiftc's runtime libs (e.g. libncurses)
#
# Output (in <output-dir>):
#   *.o                 one object per configuration
#   *.compile.log       compiler stderr for each configuration
#   summary.json        merged metrics for all six configurations
#   summary.table.txt   human-readable rendering of the same data
#
# This is a STATIC analysis harness only: objects are never linked, loaded or
# run. No device, simulator or network is required (or used).

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$HERE/matrix.swift"

if [[ $# -ne 1 ]]; then
    echo "usage: $0 <output-dir>" >&2
    exit 2
fi
OUT_DIR="$1"
mkdir -p "$OUT_DIR"

SWIFTC="${SWIFTC:-$HOME/.cache/omnikit-swift/linux/iphone/bin/swiftc}"

# Locate the Swift resource directory. Layouts differ: the host dir resolves
# via ../../lib/swift, the iphone cross dir via ../lib/swift. Prefer whichever
# actually exists. The iphone-side dir carries the per-platform iphoneos ABI
# libraries and is the correct one for -target arm64-apple-ios*.
SWIFTC_BIN_DIR="$(cd "$(dirname "$SWIFTC")" && pwd)"
candidate_iphone="$(cd "$SWIFTC_BIN_DIR/../lib/swift" 2>/dev/null && pwd || true)"
candidate_host="$(cd "$SWIFTC_BIN_DIR/../../lib/swift" 2>/dev/null && pwd || true)"
if [[ -n "$candidate_iphone" && -d "$candidate_iphone/iphoneos" ]]; then
    DEFAULT_RESOURCE="$candidate_iphone"
elif [[ -n "$candidate_host" && -d "$candidate_host" ]]; then
    DEFAULT_RESOURCE="$candidate_host"
else
    DEFAULT_RESOURCE="$candidate_iphone"
fi
SWIFT_RESOURCE_DIR="${SWIFT_RESOURCE_DIR:-$DEFAULT_RESOURCE}"

# Location of the SDK prebuilt .swiftmodule packages, used to map
# cross-module symbols to their owning Swift package libraries.
PREBUILT_MODULES="$SWIFT_RESOURCE_DIR/iphoneos/prebuilt-modules/16.4"

SDKROOT="${SDKROOT:-$HOME/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk}"
LLVM_NM="${LLVM_NM:-/usr/bin/llvm-nm}"
LLVM_OBJDUMP="${LLVM_OBJDUMP:-/usr/bin/llvm-objdump}"

for bin in "$SWIFTC" "$LLVM_NM" "$LLVM_OBJDUMP"; do
    if [[ ! -x "$bin" ]]; then
        echo "ERROR: required binary not found or not executable: $bin" >&2
        exit 1
    fi
done
if [[ ! -d "$SWIFT_RESOURCE_DIR" ]]; then
    echo "ERROR: SWIFT_RESOURCE_DIR not found: $SWIFT_RESOURCE_DIR" >&2
    exit 1
fi
if [[ ! -d "$SDKROOT" ]]; then
    echo "ERROR: SDKROOT not found: $SDKROOT" >&2
    exit 1
fi

# Deployment targets to sweep.
DEPLOY_TARGETS=(16.0 17.0 18.0)
# Optimization levels to sweep (affects the config label and the -O flag).
OPT_LEVELS=(Onone O)
# Map a human label to the actual swiftc flag.
declare -A OPT_FLAG=([Onone]="-Onone" [O]="-O")

# The SDK's own reported version (SDKSettings.json), recorded factually because
# the LC_BUILD_VERSION `sdk` field follows this image, not the deployment target.
SDK_VERSION="unknown"
SDKSETTINGS="$SDKROOT/SDKSettings.json"
if [[ -f "$SDKSETTINGS" ]] && command -v python3 >/dev/null 2>&1; then
    SDK_VERSION="$(python3 -c "import json;print(json.load(open('$SDKSETTINGS')).get('Version','unknown'))" 2>/dev/null || echo unknown)"
fi

# Render a newline-separated list into a JSON string array body (no brackets).
to_json_array() {
    local line out=""
    while IFS= read -r line; do
        [[ -z "$line" ]] && continue
        out+="\"$line\","
    done <<<"$1"
    printf '%s' "${out%,}"
}

# Report the undefined symbols that begin with swift / _swift.
swift_imports_of() {
    "$LLVM_NM" -u "$1" 2>/dev/null | awk '{print $NF}' \
        | grep -E '^(_?swift_|swift\.)' | sort -u || true
}

# Undefined symbols that are not swift-runtime entry points.
non_swift_undefined_of() {
    "$LLVM_NM" -u "$1" 2>/dev/null | awk '{print $NF}' \
        | grep -Ev '^(_?swift_|swift\.)' | grep -E '.+' | sort -u || true
}

# Swift libraries the object will bind at load time, inferred from the
# undefined symbol set. There is no link step here (static analysis only), so
# ownership is derived from symbol shape:
#   * `_swift_*`  -> runtime entry points, owned by libswiftCore
#   * `_$s..`     -> mangled stdlib / specialization symbols, owned by libswiftCore
#                    (module prefixes like Sa (Array), SD (Dictionary), Si (Int), etc.)
#   * any symbol whose mangled form references a module present in the SDK's
#     prebuilt-modules tree -> the corresponding Swift package library.
# The result is the sorted, unique list of owning libraries.
package_library_bindings_of() {
    local sym dem mod libs=""
    while IFS= read -r sym; do
        [[ -z "$sym" ]] && continue
        dem="${sym#_}"
        if [[ "$dem" == swift_* ]]; then
            libs+="libswiftCore"$'\n'
            continue
        fi
        if [[ "$dem" == \$s* || "$dem" == \$sSo* ]]; then
            # Stdlib / ObjC-bridged stdlib specializations live in libswiftCore.
            libs+="libswiftCore"$'\n'
            continue
        fi
        # Cross-module reference: take the leading identifier as the module.
        mod="$(printf '%s' "$dem" | sed -n 's/^\$s[0-9]*\([A-Za-z_][A-Za-z0-9_]*\).*/\1/p')"
        if [[ -n "$mod" ]] && find "$PREBUILT_MODULES" -maxdepth 1 -name "$mod.swiftmodule" 2>/dev/null | grep -q .; then
            libs+="lib${mod}"$'\n'
        fi
    done < <("$LLVM_NM" -u "$1" 2>/dev/null | awk '{print $NF}')
    printf '%s' "$(printf '%s' "$libs" | grep -E '.+' | sort -u)"
}

entry_of() {
    "$LLVM_OBJDUMP" --macho --private-headers "$1" 2>/dev/null \
        | awk '/LC_BUILD_VERSION/{f=1} f&&$1=="platform"{print "platform "$2} f&&$1=="sdk"{print "sdk "$2} f&&$1=="minos"{print "minos "$2}'
}

bv_value() {
    local key="$1"
    awk -v k="$key" '$1==k{print $2}' <<<"$2"
}

json_entries=()

for target in "${DEPLOY_TARGETS[@]}"; do
    for opt in "${OPT_LEVELS[@]}"; do
        label="ios${target}-${opt}"
        obj="$OUT_DIR/${label}.o"

        echo "== building ${label} ==" >&2
        "$SWIFTC" \
            -target "arm64-apple-ios${target}" \
            -sdk "$SDKROOT" \
            -resource-dir "$SWIFT_RESOURCE_DIR" \
            "${OPT_FLAG[$opt]}" \
            -c \
            -o "$obj" \
            "$SRC" 2>"$OUT_DIR/${label}.compile.log"

        size="$(stat -c %s "$obj" 2>/dev/null || stat -f %z "$obj")"
        bv="$(entry_of "$obj")"
        platform="$(bv_value platform "$bv")"
        sdk_reported="$(bv_value sdk "$bv")"
        minos="$(bv_value minos "$bv")"

        swift_imports="$(swift_imports_of "$obj")"
        non_swift="$(non_swift_undefined_of "$obj")"
        package_libs="$(package_library_bindings_of "$obj")"

        printf '  size=%s minos=%s sdk=%s swift_imports=%s\n' \
            "$size" "$minos" "$sdk_reported" \
            "$(grep -cE '.+' <<<"$swift_imports" || true)" >&2

        imp_json="$(to_json_array "$swift_imports")"
        ns_json="$(to_json_array "$non_swift")"
        pk_json="$(to_json_array "$package_libs")"
        json_entries+=("{\"config\":\"${label}\",\"target\":\"arm64-apple-ios${target}\",\"opt\":\"-O${opt}\",\"object\":\"${label}.o\",\"bytes\":${size},\"platform\":\"${platform}\",\"minos_os\":\"${minos}\",\"sdk_reported\":\"${sdk_reported}\",\"undefined_swift_runtime_imports\":[${imp_json}],\"non_swift_undefined\":[${ns_json}],\"package_library_bindings\":[${pk_json}]}")
    done
done

entry_list="[$(IFS=,; printf '%s' "${json_entries[*]}")]"

{
    printf '{\n'
    printf '  "toolchain": {\n'
    printf '    "swiftc": "%s",\n' "$SWIFTC"
    printf '    "swift_version": "%s",\n' "$("$SWIFTC" -version 2>/dev/null | head -1)"
    printf '    "sdkroot": "%s",\n' "$SDKROOT"
    printf '    "sdk_version_reported": "%s",\n' "$SDK_VERSION"
    printf '    "swift_resource_dir": "%s",\n' "$SWIFT_RESOURCE_DIR"
    printf '    "source": "%s"\n' "$SRC"
    printf '  },\n'
    printf '  "configurations": %s\n' "$entry_list"
    printf '}\n'
} >"$OUT_DIR/summary.json"

{
    printf '%-18s %-7s %-6s %-6s %9s  %s\n' \
        "config" "opt" "minos" "sdk" "bytes" "undefined swift runtime imports"
    printf '%-18s %-7s %-6s %-6s %9s  %s\n' \
        "------" "---" "-----" "---" "-----" "-----------------------------"
    for target in "${DEPLOY_TARGETS[@]}"; do
        for opt in "${OPT_LEVELS[@]}"; do
            label="ios${target}-${opt}"
            obj="$OUT_DIR/${label}.o"
            size="$(stat -c %s "$obj" 2>/dev/null || stat -f %z "$obj")"
            bv="$(entry_of "$obj")"
            minos="$(bv_value minos "$bv")"
            sdk_reported="$(bv_value sdk "$bv")"
            imports="$(swift_imports_of "$obj" | tr '\n' ' ' | sed 's/ $//')"
            printf '%-18s %-7s %-6s %-6s %9s  %s\n' \
                "$label" "${OPT_FLAG[$opt]}" "$minos" "$sdk_reported" "$size" "$imports"
        done
    done
} >"$OUT_DIR/summary.table.txt"

echo "done: $OUT_DIR/summary.json and $OUT_DIR/summary.table.txt" >&2