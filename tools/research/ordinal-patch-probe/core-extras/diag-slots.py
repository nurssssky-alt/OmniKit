#!/usr/bin/env python3
"""Build a diagnostic libCore carrier with a distinct zero slot per alias.

The regular carrier aliases all missing libswiftCore symbols to one zero data
slot. A crash there is reported against the first Mach-O symtab entry at that
address, which is not necessarily the called symbol. This diagnostic build
gives each of the 39 non-`_validate` aliases its own zero slot, so the crash
report's imageOffset maps uniquely to the symbol Claude calls.

Usage: diag-slots.py [--push]
Prints the offset -> symbol map after building `libCore-diag.dylib`.
"""
import os
import subprocess
import sys

here = os.path.dirname(os.path.abspath(__file__))
sdk = os.path.expanduser("~/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk")
clang = os.path.expanduser("~/.cache/omnikit-theos/toolchain/linux/host/bin/clang")
ld64_lld = os.path.expanduser("~/.swiftpm/swift-sdks/darwin.artifactbundle/toolset/bin/orig/ld64.lld")
ldid = os.path.expanduser("~/.cache/omnikit-swift/linux/iphone/bin/ldid")
validate = "_$sSS9_validate_2asSSSgSRy8CodeUnitQzG_xmts16_UnicodeEncodingRzlFZ"


def run(cmd):
    subprocess.run(cmd, check=True)


def main():
    push = "--push" in sys.argv
    work = "/tmp/libCore-diag"
    os.makedirs(work, exist_ok=True)
    stubs = [s.strip() for s in open(os.path.join(here, "libCore-stubs.txt")) if s.strip()]
    stubs = [s for s in stubs if s != "_omnikit_core_stub_zero"]
    with open(os.path.join(work, "diag.c"), "w") as f:
        f.write("/* diagnostic: distinct zero slot per alias */\n")
        f.write("__attribute__((used, aligned(8))) const unsigned long omnikit_diag_zero[128] = {0};\n")
        for i, sym in enumerate(stubs):
            f.write('__asm__(".globl %s\\n.no_dead_strip %s\\n.set %s, _omnikit_diag_zero + %d\\n");\n'
                    % (sym, sym, sym, i * 8))
    run([clang, "-target", "arm64-apple-ios16.0", "-isysroot", sdk, "-O2", "-c",
         os.path.join(work, "diag.c"), "-o", os.path.join(work, "diag.o")])
    obj = os.path.join(here, "StringValidate.o")
    if not os.path.exists(obj):
        sys.exit("run ./build.sh first to produce StringValidate.o (or copy it there)")
    exports = os.path.join(work, "exports.txt")
    with open(exports, "w") as f:
        f.write("\n".join(stubs + [validate]) + "\n")
    dylib = os.path.join(work, "libCore-diag.dylib")
    run([ld64_lld, "-arch", "arm64", "-platform_version", "ios", "16.0", "16.5",
         "-syslibroot", sdk, os.path.join(work, "diag.o"), obj, "-dylib",
         "-install_name", "/var/jb/tmp/np/libCore.dylib",
         "-reexport_library", os.path.join(sdk, "usr/lib/swift/libswiftCore.tbd"),
         "-exported_symbols_list", exports,
         "-L" + os.path.join(sdk, "usr/lib"), "-lSystem", "-lobjc", "-o", dylib])
    run([ldid, "-S", dylib])
    out = subprocess.run(["llvm-nm", "-n", dylib], check=True, capture_output=True, text=True).stdout
    for line in out.splitlines():
        p = line.split()
        if len(p) == 3 and p[1] == "S":
            print("%s  %s" % (p[0], p[2]))
    if push:
        run(["scp", "-qO", dylib, "ipad:/var/jb/tmp/np/libCore.dylib"])
        run(["ssh", "ipad", "chmod 755 /var/jb/tmp/np/libCore.dylib"])


if __name__ == "__main__":
    main()
