#!/usr/bin/env python3
"""Classify the 627 unclassified SwiftUI strong imports of Claude by the kind
of Swift symbol they refer to (function, accessor, metadata, descriptor,
witness table, thunk). Run with swift-demangle on PATH."""
import collections
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
doc = json.loads((ROOT / "docs/research/claude-requirements.json").read_text())


def classify(demangled: str) -> str:
    if "associated type descriptor" in demangled:
        return "AssociatedTypeDescriptor"
    if "protocol descriptor" in demangled:
        return "ProtocolDescriptor"
    if "protocol conformance descriptor" in demangled:
        return "ConformanceDescriptor"
    if "method descriptor" in demangled:
        return "MethodDescriptor"
    if "property descriptor" in demangled:
        return "PropertyDescriptor"
    if "nominal type descriptor" in demangled or re.search(r"nominal type descriptor", demangled):
        return "NominalTypeDescriptor"
    if "associated conformance descriptor" in demangled:
        return "AssociatedConformanceDescriptor"
    if "base conformance descriptor" in demangled:
        return "BaseConformanceDescriptor"
    if "metadata accessor" in demangled:
        return "MetadataAccessor"
    if "type metadata" in demangled or "reflection metadata" in demangled:
        return "Metadata"
    if "witness table" in demangled:
        return "WitnessTable"
    if "dispatch thunk" in demangled or "thunk" in demangled:
        return "Thunk"
    if re.search(r"\b(getter|setter|modify accessor|read accessor)\b", demangled):
        return "Accessor"
    if " -> " in demangled or demangled.endswith(")"):
        return "Function"
    return "Other"


def main() -> int:
    rows = [r["symbol"] for r in doc["requirements"]
            if r["library"] == "SwiftUI" and r["stage"] == "unclassified"
            and r["requirement"] == "strong"]
    out = subprocess.run(["swift-demangle"], input="\n".join(rows) + "\n",
                         capture_output=True, text=True, check=True).stdout.splitlines()
    kinds = collections.Counter(classify(line) for line in out)
    total = sum(kinds.values())
    print(f"SwiftUI strong unclassified: {total}")
    for kind, count in kinds.most_common():
        print(f"{count:5d} {kind}")
    # A family view: how many are View-extension members (names starting with
    # the SwiftUI.View protocol extension mangling "4ViewP") versus types.
    ideals = sum(1 for sym in rows if "4ViewP" in sym)
    print(f"View protocol-extension members: {ideals}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
