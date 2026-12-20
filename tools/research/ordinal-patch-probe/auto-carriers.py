#!/usr/bin/env python3
"""Build path-rewrite carriers for Claude's remaining missing framework symbols.

Research experiment, not a compatibility implementation. The launcher
`launchpatch` (launchpatch.c) rewrites LC_LOAD_DYLIB paths of a suspended
Claude to per-library carriers under /var/jb/tmp/np; each carrier re-exports
the SDK 16.5 TBD of the real framework and adds zero data stubs for the
symbols Claude imports from that framework which the 16.5 TBD does not export.

Usage:
  auto-carriers.py analyze [--binary PATH]        # report missing per library
  auto-carriers.py build LIBRARY                  # build one carrier
  auto-carriers.py all [--binary PATH] [--host ipad] [--apply]
  auto-carriers.py run [--host ipad]              # launchpatch only
"""

import argparse
import collections
import os
import re
import subprocess
import sys
import yaml

SDK = os.path.expanduser("~/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk")
CLANG = os.path.expanduser("~/.cache/omnikit-theos/toolchain/linux/host/bin/clang")
LD64_LLD = os.path.expanduser("~/.swiftpm/swift-sdks/darwin.artifactbundle/toolset/bin/orig/ld64.lld")
LDID = os.path.expanduser("~/.cache/omnikit-swift/linux/iphone/bin/ldid")
MAIN = "/tmp/claude-main"
DEVICE = "ipad"
DEVICE_ROOT = "/var/jb/tmp"
NP = DEVICE_ROOT + "/np"
OTH = DEVICE_ROOT + "/oth"
APP = "/var/containers/Bundle/Application/DF775A91-E862-4A80-8C4A-FC4DFBEFBDAE/Claude.app/Claude"
WORK = os.path.expanduser("~/omnikit-auto-carriers")

# Libraries that already have a carrier under tools/research (SwiftUI,
# libswift_Concurrency, Foundation, libswiftCore, AppIntents); their carriers
# predate this script and keep their original names.
PREBUILT = {
    "/System/Library/Frameworks/AppIntents.framework/AppIntents": "libAI.dylib",
    "/usr/lib/swift/libswift_Concurrency.dylib": "libConc.dylib",
    "/usr/lib/swift/libswiftCore.dylib": "libCore.dylib",
    "/System/Library/Frameworks/Foundation.framework/Foundation": "libFdn.dylib",
    "/System/Library/Frameworks/SwiftUI.framework/SwiftUI": "libSwiftUIc.dylib",
}

# The packaged adapters already inserted under /var/jb/tmp/oth; these replace
# the iOS 16 missing system libraries by identity (see the launch-chain doc).
OTH_INSERTS = [
    "libswiftObservation.dylib",
    "libswiftSynchronization.dylib",
    "libswift_errno.dylib",
    "libswift_signal.dylib",
    "libswift_stdio.dylib",
    "libOmniKitSwiftMetadata.dylib",
    "libOmniKitStaticArrays.dylib",
    "libOmniKitSwiftUI.dylib",
    "libOmniKitSymbols.dylib",
]


def run(cmd, **kw):
    return subprocess.run(cmd, check=True, text=True, capture_output=True, **kw)


def dylib_paths(binary):
    """Return the LC_LOAD_DYLIB / LC_LOAD_WEAK_DYLIB / LC_REEXPORT_DYLIB paths."""
    out = run(["llvm-objdump", "--macho", "--all-headers", binary]).stdout
    lines = out.splitlines()
    paths = []
    for i, line in enumerate(lines):
        if re.search(r"cmd LC_(LOAD|LOAD_WEAK|REEXPORT)_DYLIB\b", line):
            for j in range(i + 1, min(i + 6, len(lines))):
                m = re.search(r"name (.+?) \(offset", lines[j])
                if m:
                    paths.append(m.group(1).strip())
                    break
    return paths


def bind_imports(binary):
    """Return {library short name: set of imported symbol names}."""
    out = run(["llvm-objdump", "--macho", "--dyld-info", binary]).stdout
    imports = collections.defaultdict(set)
    for line in out.splitlines():
        p = line.split()
        if len(p) == 8 and p[4] == "bind":
            imports[p[6]].add(p[7])
    return imports


def tbd_for(path):
    """Find the SDK 16.5 TBD stub for a framework or swift runtime dylib."""
    name = os.path.basename(path)
    parts = path.split("/")
    stem = name[:-len(".dylib")] if name.endswith(".dylib") else name
    cands = []
    if "Frameworks" in parts:
        fw = parts[parts.index("Frameworks") + 1]
        cands.append(os.path.join(SDK, "System/Library/Frameworks", fw, name + ".tbd"))
    cands.append(os.path.join(SDK, "usr/lib/swift", stem + ".tbd"))
    cands.append(os.path.join(SDK, "usr/lib", name + ".tbd"))
    cands.append(os.path.join(SDK, "usr/lib", stem + ".tbd"))
    for c in cands:
        if os.path.exists(c):
            return c
    return None


_tbd_cache = {}


def tbd_exports(path):
    if path not in _tbd_cache:
        txt = open(path).read()
        ex = set()
        for doc in yaml.safe_load_all(re.sub(r"^---\s+!tapi-tbd", "---", txt, flags=re.M)):
            if not isinstance(doc, dict):
                continue
            # TAPI lists symbols a library re-exports from another dylib
            # (e.g. libSystem.B's bzero/memcpy/memset from libsystem_platform,
            # UIKit's and libc++'s reexports) under "reexports". Only reading
            # "exports" stubbed them as zero data, so any call jumped to
            # __const and died with SIGILL.
            groups = (doc.get("exports", []) or []) + (doc.get("reexports", []) or [])
            for grp in groups:
                for sym in grp.get("symbols", []) or []:
                    ex.add(sym)
                for sym in grp.get("weak-symbols", []) or []:
                    ex.add(sym)
                # TAPI v4 lists Objective-C classes separately; an entry
                # "NSFoo" exports both _OBJC_CLASS_$_NSFoo and
                # _OBJC_METACLASS_$_NSFoo. Ignoring this made every ObjC
                # class look missing and produced bogus zero-stub classes.
                for cls in grp.get("objc-classes", []) or []:
                    ex.add("_OBJC_CLASS_$_" + cls)
                    ex.add("_OBJC_METACLASS_$_" + cls)
        _tbd_cache[path] = ex
    return _tbd_cache[path]


def resolve_short(short, paths):
    """Map a bind-table short name to the full LC_LOAD_DYLIB path.

    Bind entries name the dylib without .dylib and with .A/.B version suffixes
    stripped (libobjc.A.dylib -> libobjc); Swift framework imports use the
    framework name (SwiftUI, Foundation) while runtime libraries keep the
    libswift prefix (libswiftCore, libswift_Concurrency).
    """
    names = {p.split("/")[-1]: p for p in paths}
    for p in paths:
        base = p.split("/")[-1]
        stem = base[:-len(".dylib")] if base.endswith(".dylib") else base
        if stem == short:
            return p
        if stem.split(".")[0] == short:
            return p
        if "Frameworks" in p.split("/"):
            fw = p.split("/Frameworks/")[1].split("/")[0]
            if fw == short:
                return p
    return None


def analyze(binary):
    """Return {full path: {"total", "tbd", "missing"}} for each imported library."""
    paths = dylib_paths(binary)
    imports = bind_imports(binary)
    report = {}
    for short, syms in sorted(imports.items()):
        if short in ("weak", "flat-namespace"):
            continue
        path = resolve_short(short, paths)
        if path is None:
            continue
        tbd = tbd_for(path)
        exp = tbd_exports(tbd) if tbd else set()
        missing = sorted(s for s in syms if s not in exp)
        report[path] = {"total": len(syms), "tbd": tbd, "missing": missing}
    return report


def carrier_name(path):
    """Deterministic carrier filename for a system library path."""
    if path in PREBUILT:
        return PREBUILT[path]
    base = os.path.basename(path)
    name = base[:-len(".dylib")] if base.endswith(".dylib") else base
    if path.startswith("/usr/lib/swift/"):
        # libswiftCore -> libCore, libswift_Concurrency -> libConc, libswiftXPC -> libXPC
        if name == "libswiftCore":
            return "libCore.dylib"
        if name == "libswift_Concurrency":
            return "libConc.dylib"
        name = name.replace("libswift", "lib")
    return "lib" + name + "c.dylib"


def stub_symbol(short, symbol):
    """Return a valid C identifier for a Mach-O symbol name."""
    return re.sub(r"[^A-Za-z0-9_]", "_", symbol.lstrip("_"))


def _objc_class_names(missing):
    """Split remaining Objective-C class symbols out of the zero-stub list.

    The runtime dereferences these as class_t structures, so a zero data
    alias makes map_images_nolock crash. They get real (empty) root classes
    compiled as Objective-C instead."""
    classes = []
    rest = []
    for sym in missing:
        for prefix in ("_OBJC_CLASS_$_", "_OBJC_METACLASS_$_"):
            if sym.startswith(prefix):
                name = sym[len(prefix):]
                if name and name.isidentifier() and name not in classes:
                    classes.append(name)
                break
        else:
            rest.append(sym)
    return classes, rest


def generate_stub_file(path, missing, out_c):
    base = stub_symbol(carrier_name(path).rsplit(".", 1)[0], "")
    classes, rest = _objc_class_names(missing)
    mfile = out_c[:-2] + ".m" if out_c.endswith(".c") else out_c + ".m"
    with open(out_c, "w") as f:
        f.write("/* auto-generated: %s */\n" % path)
        f.write("const unsigned long omnikit_%s_stub_zero = 0;\n" % base)
        for sym in rest:
            asm = ('.globl %s\n.no_dead_strip %s\n%s = _omnikit_%s_stub_zero\n'
                   % (sym, sym, sym, base))
            f.write('__asm__("%s");\n' % asm.replace("\n", "\\n"))
    if classes:
        with open(mfile, "w") as f:
            f.write("/* auto-generated Objective-C root classes: %s */\n" % path)
            for name in classes:
                f.write("__attribute__((objc_root_class))\n")
                f.write("@interface %s\n@end\n@implementation %s\n@end\n" % (name, name))
    else:
        try:
            os.unlink(mfile)
        except OSError:
            pass
    return mfile if classes else None


def build_carrier(path, missing, name, outdir, push, tbd=None):
    """Build a carrier for `path` re-exporting `tbd` (or standalone with stubs
    only when no SDK 16.5 stub exists), and push it to the device."""
    os.makedirs(outdir, exist_ok=True)
    stem = name[:-len(".dylib")]
    cfile = os.path.join(outdir, stem + ".c")
    ofile = os.path.join(outdir, stem + ".o")
    dylib = os.path.join(outdir, name)
    mfile = generate_stub_file(path, missing, cfile)
    run([CLANG, "-target", "arm64-apple-ios16.0", "-isysroot", SDK, "-O2", "-c", cfile, "-o", ofile])
    objects = [ofile]
    if mfile:
        mobj = os.path.join(outdir, stem + ".m.o")
        run([CLANG, "-target", "arm64-apple-ios16.0", "-isysroot", SDK,
             "-fobjc-runtime=ios-16.0", "-O2", "-c", mfile, "-o", mobj])
        objects.append(mobj)
    ld = [LD64_LLD, "-arch", "arm64", "-platform_version", "ios", "16.0", "16.5",
          "-syslibroot", SDK] + objects + ["-dylib", "-install_name", NP + "/" + name]
    if tbd:
        ld += ["-reexport_library", tbd]
    ld += ["-L" + os.path.join(SDK, "usr/lib"), "-lSystem", "-lobjc", "-o", dylib]
    run(ld)
    run([LDID, "-S", dylib])
    if push:
        run(["scp", "-qO", dylib, "%s:%s/%s" % (DEVICE, NP, name)])
        run(["ssh", DEVICE, "chmod 755 %s/%s" % (NP, name)])
    return dylib


def run_launchpatch(host, pairs):
    """Run launchpatch on the device with the given PATHPAIRS list."""
    env_pairs = ";".join(pairs)
    inserts = ":".join(OTH + "/" + lib for lib in OTH_INSERTS)
    # OMNIKIT_* live in launchpatch's own environment; the trailing arguments
    # become the child's environment (DYLD_LIBRARY_PATH, DYLD_INSERT_LIBRARIES).
    remote = (
        "cd %s && OMNIKIT_PATHPAIRS=%s OMNIKIT_ORDINALPATCHES=%s ./launchpatch %s "
        "DYLD_LIBRARY_PATH=%s DYLD_INSERT_LIBRARIES=%s 2>&1"
        % (DEVICE_ROOT, sh_quote(env_pairs), sh_quote("_$ss20__StaticArrayStorageCN=100"),
           APP, OTH, inserts)
    )
    proc = subprocess.run(["ssh", host, remote], text=True, capture_output=True)
    return proc.stdout + proc.stderr


def sh_quote(s):
    return "'" + s.replace("'", "'\\''") + "'"


def existing_pairs():
    """Pairs for carriers already on the device under /var/jb/tmp/np."""
    pairs = []
    for path, name in PREBUILT.items():
        pairs.append("%s=>%s/%s" % (path, NP, name))
    return pairs


def parse_next_failure(output):
    """Return (path, symbol) from a dyld Symbol-not-found line, or None."""
    sym = None
    for line in output.splitlines():
        m = re.search(r"Symbol not found: (\S+)", line)
        if m:
            sym = m.group(1)
            break
    if sym is None:
        return None
    exp = None
    for line in output.splitlines():
        m = re.search(r"Expected in:.*? (\S+)$", line)
        if m:
            exp = m.group(1)
            break
    if exp is None:
        # Expected-in line may be formatted differently; look for a framework path.
        return None
    return exp, sym


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("mode", choices=["analyze", "build", "all", "run", "next"])
    ap.add_argument("target", nargs="?")
    ap.add_argument("--binary", default=MAIN)
    ap.add_argument("--host", default=DEVICE)
    ap.add_argument("--out", default=WORK)
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--push", action="store_true")
    args = ap.parse_args()

    report = analyze(args.binary)

    if args.mode == "analyze":
        for path in sorted(report, key=lambda p: -len(report[p]["missing"])):
            r = report[path]
            tbd = os.path.basename(r["tbd"]) if r["tbd"] else "NONE"
            print("%-70s total=%4d missing=%4d tbd=%s" % (path, r["total"], len(r["missing"]), tbd))
        return

    if args.mode == "build":
        target = args.target
        if target not in report:
            # allow a library short name as a convenience
            for p in report:
                if target in p:
                    target = p
                    break
        if target not in report:
            sys.exit("unknown library: %s" % args.target)
        r = report[target]
        name = carrier_name(target)
        build_carrier(target, r["missing"], name, args.out, args.push, tbd=r["tbd"])
        if not r["tbd"]:
            print("note: no SDK 16.5 tbd; built standalone stub carrier")
        print("built %s -> %s/%s (%d stubs)" % (target, NP, name, len(r["missing"])))
        return

    if args.mode == "all":
        # Build every library that has missing symbols, re-exporting its SDK
        # 16.5 TBD when one exists and standing alone otherwise, except the
        # libraries already covered by the prebuilt carriers.
        pairs = existing_pairs()
        built = []
        for path in sorted(report):
            r = report[path]
            if path in PREBUILT or not r["missing"]:
                continue
            name = carrier_name(path)
            build_carrier(path, r["missing"], name, args.out, args.push, tbd=r["tbd"])
            pairs.append("%s=>%s/%s" % (path, NP, name))
            built.append((path, name, len(r["missing"]), bool(r["tbd"])))
        for path, name, n, has_tbd in built:
            print("built %s -> %s (%d stubs, %s)"
                  % (path, name, n, "reexport" if has_tbd else "standalone no-tbd"))
        if args.apply:
            print(run_launchpatch(args.host, pairs))
        return

    if args.mode == "run":
        # Pair the prebuilt carriers plus every carrier present on the device.
        present = set(run(["ssh", args.host, "ls %s" % NP]).stdout.split())
        pairs = existing_pairs()
        for path in sorted(report):
            name = carrier_name(path)
            if path in PREBUILT or name not in present:
                continue
            pairs.append("%s=>%s/%s" % (path, NP, name))
        print(run_launchpatch(args.host, pairs))
        return

    if args.mode == "next":
        # Iterate: run, read the next dyld failure, build a carrier for its
        # library (re-exporting its SDK 16.5 TBD, or standalone when no stub
        # exists), add the path pair, and repeat until dyld passes or the
        # failure names a library this script cannot answer.
        present = set(run(["ssh", args.host, "ls %s" % NP]).stdout.split())
        pairs = existing_pairs()
        covered = set(PREBUILT)
        for path in sorted(report):
            name = carrier_name(path)
            if path in PREBUILT or name not in present:
                continue
            pairs.append("%s=>%s/%s" % (path, NP, name))
            covered.add(path)
        for _ in range(64):
            output = run_launchpatch(args.host, pairs)
            print(output)
            failure = parse_next_failure(output)
            if failure is None:
                print("=== no dyld symbol failure; outcome is above ===")
                return
            path, symbol = failure
            if path in covered:
                print("=== dyld still wants symbol %s from already-covered %s ===" % (symbol, path))
                return
            if path not in report:
                print("=== failing library %s is not in Claude's imports ===" % path)
                return
            r = report[path]
            name = carrier_name(path)
            if not r["tbd"]:
                # No SDK 16.5 TBD to re-export; export only the missing stubs.
                # That satisfies dyld when the library's imports are exactly
                # the missing set. The device-side oth adapters cover the
                # libraries they replace; remaining no-tbd libraries need
                # their own standalone carrier.
                build_carrier(path, r["missing"], name, args.out, args.push)
                pairs.append("%s=>%s/%s" % (path, NP, name))
                covered.add(path)
                print("=== + %s -> %s (%d stubs, standalone no-tbd), next run ===" % (path, name, len(r["missing"])))
                continue
            build_carrier(path, r["missing"], name, args.out, args.push, tbd=r["tbd"])
            pairs.append("%s=>%s/%s" % (path, NP, name))
            covered.add(path)
            print("=== + %s -> %s (%d stubs), next run ===" % (path, name, len(r["missing"])))


if __name__ == "__main__":
    main()
