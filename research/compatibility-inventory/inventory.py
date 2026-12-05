#!/usr/bin/env python3
"""Compare a Mach-O's direct imports against libraries in an explicit process."""
import argparse
import hashlib
import json
import re
import subprocess
import frida

LIBRARIES = {
    "Foundation": "/System/Library/Frameworks/Foundation.framework/Foundation",
    "UIKit": "/System/Library/Frameworks/UIKit.framework/UIKit",
    "SwiftUI": "/System/Library/Frameworks/SwiftUI.framework/SwiftUI",
    "libswiftCore": "/usr/lib/swift/libswiftCore.dylib",
}


def imports(path):
    output = subprocess.check_output(
        ["xcrun", "llvm-objdump", "--macho", "--bind", "--lazy-bind", "--weak-bind", path],
        text=True,
    )
    found = {name: {} for name in LIBRARIES}
    for line in output.splitlines():
        match = re.search(r"\s(Foundation|UIKit|SwiftUI|libswiftCore)\s+(\S+)(.*)", line)
        if not match:
            continue
        library, symbol, suffix = match.groups()
        symbol = symbol.removeprefix("_")
        weak = "weak_import" in suffix
        found[library][symbol] = found[library].get(symbol, True) and weak
    return found


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--macho", required=True, help="Local Mach-O to inspect, without executing it")
    parser.add_argument("--pid", required=True, type=int, help="Explicit running process to inspect")
    parser.add_argument("--remote", default="127.0.0.1:27045", help="Frida device endpoint")
    parser.add_argument("--output", help="Optional JSON report path")
    parser.add_argument("--compare-global", action="store_true", help="Also load Swift overlays and search the global namespace")
    args = parser.parse_args()
    dependencies = imports(args.macho)
    if not any(dependencies.values()):
        parser.error("no imports from the selected libraries were found")
    with open(args.macho, "rb") as binary:
        digest = hashlib.file_digest(binary, "sha256").hexdigest()
    device = frida.get_device_manager().add_remote_device(args.remote)
    session = device.attach(args.pid)
    script = None
    loaded = False
    try:
        script = session.create_script('''
const open = new NativeFunction(Module.getGlobalExportByName("dlopen"), "pointer", ["pointer", "int"]);
const find = new NativeFunction(Module.getGlobalExportByName("dlsym"), "pointer", ["pointer", "pointer"]);
const close = new NativeFunction(Module.getGlobalExportByName("dlclose"), "int", ["pointer"]);
const handles = {};
rpc.exports = {
    preload(name, path) {
        const handle = open(Memory.allocUtf8String(path), 1);
        if (handle.isNull()) return false;
        handles[name] = handle;
        return true;
    },
    check(name, path, symbols) {
        if (!handles[name]) {
            handles[name] = open(Memory.allocUtf8String(path), 1);
            if (handles[name].isNull()) throw Error("dlopen failed: " + name);
        }
        return symbols.filter(symbol => find(handles[name], Memory.allocUtf8String(symbol)).isNull());
    },
    global(symbols) {
        return symbols.map(symbol => {
            const address = Module.findGlobalExportByName(symbol);
            return address === null ? null : {symbol, module: Process.findModuleByAddress(address)?.name || null};
        }).filter(result => result !== null);
    },
    cleanup() { for (const handle of Object.values(handles)) close(handle); }
};
''')
        script.load()
        loaded = True
        results = {}
        failures = False
        overlays = {}
        if args.compare_global:
            for name, path in {
                "SwiftUI": LIBRARIES["SwiftUI"],
                "libswiftFoundation": "/usr/lib/swift/libswiftFoundation.dylib",
                "libswiftUIKit": "/usr/lib/swift/libswiftUIKit.dylib",
            }.items():
                overlays[name] = script.exports_sync.preload(name, path)
        for name, path in LIBRARIES.items():
            symbols = sorted(dependencies[name])
            if not symbols:
                continue
            unresolved = []
            try:
                for offset in range(0, len(symbols), 40):
                    unresolved.extend(script.exports_sync.check(name, path, symbols[offset:offset + 40]))
            except frida.RPCException as exc:
                results[name] = {"error": str(exc), "total": len(symbols)}
                print(f"{name}: lookup failed: {exc}")
                failures = True
                continue
            strong = [symbol for symbol in unresolved if not dependencies[name][symbol]]
            weak = [symbol for symbol in unresolved if dependencies[name][symbol]]
            results[name] = {"total": len(symbols), "unresolved_strong": strong, "unresolved_weak_only": weak}
            summary = f"{name}: {len(symbols)} imports; {len(strong)} unresolved strong, {len(weak)} weak-only"
            if args.compare_global:
                elsewhere = []
                for offset in range(0, len(unresolved), 40):
                    elsewhere.extend(script.exports_sync.global_(unresolved[offset:offset + 40]))
                results[name]["found_globally"] = elsewhere
                summary += f"; {len(elsewhere)} unresolved names found globally"
            print(summary)
        if args.output:
            with open(args.output, "w") as output:
                json.dump({"input_sha256": digest, "pid": args.pid, "overlays_loaded": overlays, "libraries": results}, output, ensure_ascii=False, indent=2)
                output.write("\n")
        if failures:
            raise SystemExit("one or more library lookups failed; report is incomplete")
    finally:
        try:
            if loaded:
                try:
                    script.exports_sync.cleanup()
                finally:
                    script.unload()
        finally:
            session.detach()


if __name__ == "__main__":
    main()
