#!/usr/bin/env python3
"""Build the consolidated Claude incompatibility registry.

Reads the recorded surveys in docs/research/ and the current adapter
export lists, and writes docs/research/claude-requirements.json.

Evidence stages:
  missing_image   required library absent from iOS 16
  missing_strong  strong symbol with no iOS 16 provider
  binding_target  symbol exists but the import is bound to another library
  unclassified    candidate only; availability not established on device
"""
import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
RESEARCH = ROOT / "docs" / "research"

# Only modules with an explicit export list can be matched by name. Symbols,
# Observation and Synchronization export Swift types and are matched through
# the recorded requirement lists instead.
ADAPTERS = {
    "SwiftCore.Metadata": "Tweaks/Compatibility/SwiftCore/Metadata/exports.txt",
    "SwiftCore.StaticArrays": "Tweaks/Compatibility/SwiftCore/exports.txt",
}

# Research candidates that already implement a required symbol in a probe
# directory (not packaged). Mapping is by mangled-symbol prefix or exact name.
RESEARCH_CANDIDATES = {
    "array-specialization-probe": (
        "tools/research/array-specialization-probe/README.md",
        ("_ArrayBuffer", "ContiguousArray", "_makeUniqueAndReserveCapacityIfNotUnique",
         "_createNewBuffer", "_appendElementAssumeUniqueAndCapacity", "_consumeAndCreateNew",
         "_copyContents", "_getElementSlowPath", "_reserveCapacityAssumingUniqueBuffer",
         "_endMutation", "reserveCapacity"),
    ),
}

# Packaged install names for absent images.
IMAGE_ADAPTERS = {
    "/System/Library/Frameworks/Symbols.framework/Symbols": "libOmniKitSymbols.dylib",
    "/usr/lib/swift/libswiftObservation.dylib": "libOmniKitObservation.dylib",
    "/usr/lib/swift/libswiftSynchronization.dylib": "libOmniKitSynchronization.dylib",
    "/usr/lib/swift/libswift_errno.dylib": "libswift_errno.dylib",
    "/usr/lib/swift/libswift_signal.dylib": "libswift_signal.dylib",
    "/usr/lib/swift/libswift_stdio.dylib": "libswift_stdio.dylib",
}


def load(path):
    return json.loads((RESEARCH / path).read_text())


def adapter_exports():
    exports = {}
    for name, relative in ADAPTERS.items():
        path = ROOT / relative
        if not path.exists():
            continue
        names = {
            line.strip().lstrip("_")
            for line in path.read_text().splitlines()
            if line.strip() and not line.startswith("#")
        }
        exports[name] = names
    return exports


def owner(symbol, exports):
    bare = symbol.lstrip("_")
    return sorted(name for name, names in exports.items() if bare in names)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", default=str(RESEARCH / "claude-requirements.json"))
    args = parser.parse_args()

    imports = load("claude-ios16-imports-2026-12-06.json")
    paths = load("claude-ios16-paths.json")
    inventory = load("claude-bundle-inventory.json")
    exports = adapter_exports()

    requirements = []
    for library, report in sorted(imports["libraries"].items()):
        for kind, key in (("strong", "unresolved_strong"), ("weak", "unresolved_weak_only")):
            for symbol in report.get(key, []):
                owners = owner(symbol, exports)
                candidate = None
                for name, (_readme, marks) in RESEARCH_CANDIDATES.items():
                    if any(m in symbol for m in marks):
                        candidate = name
                        break
                if candidate and not owners:
                    requirements.append({
                        "library": library,
                        "symbol": symbol,
                        "requirement": kind,
                        "stage": "research_candidate",
                        "candidate": candidate,
                        "adapters": [],
                    })
                    continue
                exact = symbol.lstrip("_")
                stage = "binding_target" if any(
                    exact in names for names in exports.values()) and not owners else (
                        "implemented" if owners else "unclassified")
                requirements.append({
                    "library": library,
                    "symbol": symbol,
                    "requirement": kind,
                    "stage": stage,
                    "adapters": owners,
                })

    missing_images = []
    for dependency in paths["dependencies"]:
        if dependency.get("shared_cache") or dependency.get("accessible"):
            continue
        missing_images.append({
            "path": dependency["path"],
            "attributes": dependency.get("attributes", []),
            "adapters": [IMAGE_ADAPTERS[dependency["path"]]]
            if dependency["path"] in IMAGE_ADAPTERS else [],
        })

    document = {
        "schema_version": 1,
        "application": {
            "bundle": inventory["bundle_identifier"],
            "version": inventory.get("version"),
            "build": inventory.get("build"),
            "main_sha256": imports["input_sha256"],
            "device_os": "iPadOS 16.7.16",
        },
        "source_surveys": [
            "claude-ios16-imports-2026-12-06.json",
            "claude-ios16-paths-2026-12-05.json",
            "claude-bundle-inventory.json",
        ],
        "missing_images": missing_images,
        "adapters": sorted(exports),
        "requirements": requirements,
        "counts": {},
    }
    counts = document["counts"]
    for entry in requirements:
        key = f'{entry["library"]}:{entry["requirement"]}:{entry["stage"]}'
        counts[key] = counts.get(key, 0) + 1
    counts["missing_images"] = len(missing_images)

    Path(args.output).write_text(json.dumps(document, indent=2) + "\n")
    print(json.dumps(counts, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
