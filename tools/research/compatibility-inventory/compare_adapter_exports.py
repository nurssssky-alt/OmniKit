#!/usr/bin/env python3
"""Compare one Mach-O's imports from a named library with an adapter's exports."""
import argparse
import hashlib
import json
import re
import subprocess
from pathlib import Path


def parse_imports(text, library):
    found = {}
    pattern = re.compile(r"\s" + re.escape(library) + r"\s+(\S+)(.*)")
    for line in text.splitlines():
        match = pattern.search(line)
        if match:
            name, suffix = match.groups()
            found[name] = found.get(name, True) and "weak_import" in suffix
    return found


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--macho", required=True, type=Path)
    parser.add_argument("--adapter", required=True, type=Path)
    parser.add_argument("--library", required=True, help="Provider name shown by llvm-objdump")
    parser.add_argument("--arch", default="arm64", help="Mach-O architecture (default: arm64)")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    binds = subprocess.check_output(["xcrun", "llvm-objdump", "--macho", "--arch=" + args.arch, "--bind", "--lazy-bind", "--weak-bind", str(args.macho)], text=True)
    imports = parse_imports(binds, args.library)
    if not imports:
        parser.error("no imports from the selected library")
    symbols = subprocess.check_output(["nm", "--arch=" + args.arch, "-gU", str(args.adapter)], text=True)
    exports = {line.split()[-1] for line in symbols.splitlines() if line.split()}
    missing_strong = sorted(name for name, weak in imports.items() if not weak and name not in exports)
    missing_weak = sorted(name for name, weak in imports.items() if weak and name not in exports)
    def digest(path):
        with path.open("rb") as file:
            return hashlib.file_digest(file, "sha256").hexdigest()
    report = {
        "input_sha256": digest(args.macho), "adapter_sha256": digest(args.adapter),
        "library": args.library, "architecture": args.arch, "import_count": len(imports),
        "missing_strong": missing_strong, "missing_weak_only": missing_weak,
        "scope": "export names only; not proof of binding, ABI, or behavior",
    }
    if args.output:
        args.output.write_text(json.dumps(report, indent=2) + "\n")
    print(f"{args.library}: {len(imports)} imports; {len(missing_strong)} missing strong, {len(missing_weak)} weak-only")


if __name__ == "__main__":
    main()
