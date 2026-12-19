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
import os
import re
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

# Ordered rule table grouping requirement symbols into roadmap families. Each
# rule is (prefix, markers, family): a symbol matches when it starts with the
# mangled prefix and every demangled marker appears in it. The prefix is the
# mangled form of the Swift declaration the symbol belongs to, so an extension
# of an Objective-C class starts with the class's own mangled name
# (`$sSo6UIMenu`). The markers are the demangled type and protocol names the
# symbol exposes. The first matching rule wins; an unmatched symbol reports its
# library name.
FAMILY_RULES = {
    "SwiftUI": (
        ("$s7SwiftUI", ("ScrollPhase",), "SwiftUI.Scroll"),
        ("$s7SwiftUI", ("ScrollPosition",), "SwiftUI.Scroll"),
        ("$s7SwiftUI", ("ScrollGeometry",), "SwiftUI.Scroll"),
        ("$s7SwiftUI", ("Transition",), "SwiftUI.Transition"),
        ("$s7SwiftUI", ("AnyTransition",), "SwiftUI.Transition"),
        ("$s7SwiftUI", ("Animation",), "SwiftUI.Animation"),
        ("$s7SwiftUI", ("Spring",), "SwiftUI.Animation"),
        ("$s7SwiftUI", ("UnitCurve",), "SwiftUI.Animation"),
        ("$s7SwiftUI", ("Keyframe",), "SwiftUI.Animation"),
        ("$s7SwiftUI", ("Environment",), "SwiftUI.Environment"),
        ("$s7SwiftUI", ("EnvironmentValues",), "SwiftUI.Environment"),
        ("$s7SwiftUI", ("MeshGradient",), "SwiftUI.Visual"),
        ("$s7SwiftUI", ("Shader",), "SwiftUI.Visual"),
        ("$s7SwiftUI", ("VisualEffect",), "SwiftUI.Visual"),
        ("$s7SwiftUI", ("ColorEffect",), "SwiftUI.Visual"),
        ("$s7SwiftUI", ("TextRenderer",), "SwiftUI.TextOrSubviews"),
        ("$s7SwiftUI", ("TextSelection",), "SwiftUI.TextOrSubviews"),
        ("$s7SwiftUI", ("Subview",), "SwiftUI.TextOrSubviews"),
        ("$s7SwiftUI", ("SubviewsCollection",), "SwiftUI.TextOrSubviews"),
        ("$s7SwiftUI", ("View",), "SwiftUI.View"),
        ("$s7SwiftUI", ("Presentation",), "SwiftUI.Presentation"),
        ("$s7SwiftUI", ("Sheet",), "SwiftUI.Presentation"),
        ("$s7SwiftUI", ("Popover",), "SwiftUI.Presentation"),
        ("$s7SwiftUI", ("SensoryFeedback",), "SwiftUI.Sensory"),
        ("$s7SwiftUI", ("Toolbar",), "SwiftUI.Toolbar"),
        ("$s7SwiftUI", ("Glass",), "SwiftUI.Visual"),
        ("$s7SwiftUI", ("HoverEffect",), "SwiftUI.Visual"),
        ("$s7SwiftUI", ("ScrollEdgeEffect",), "SwiftUI.Visual"),
        ("$s7SwiftUI", ("Color",), "SwiftUI.Visual"),
        ("$s7SwiftUI", ("Shape",), "SwiftUI.Visual"),
        ("$s7SwiftUI", ("Path",), "SwiftUI.Visual"),
        ("$s7SwiftUI", ("RedactionReasons",), "SwiftUI.Visual"),
        ("$s7SwiftUI", ("ContentShapeKinds",), "SwiftUI.Visual"),
        ("$s7SwiftUI", ("CoordinateSpace",), "SwiftUI.Geometry"),
        ("$s7SwiftUI", ("GeometryProxy",), "SwiftUI.Geometry"),
        ("$s7SwiftUI", ("_GeometryGroupEffect",), "SwiftUI.Geometry"),
        ("$s7SwiftUI", ("MagnifyGesture",), "SwiftUI.Gesture"),
        ("$s7SwiftUI", ("DragGesture",), "SwiftUI.Gesture"),
        ("$s7SwiftUI", ("SpatialTapGesture",), "SwiftUI.Gesture"),
        ("$s7SwiftUI", ("DragSession",), "SwiftUI.Gesture"),
        ("$s7SwiftUI", ("DeviceHinge",), "SwiftUI.Gesture"),
        ("$s7SwiftUI", ("UIGestureRecognizerRepresentable",), "SwiftUI.Gesture"),
        ("$s7SwiftUI", ("KeyPress",), "SwiftUI.Keyboard"),
        ("$s7SwiftUI", ("KeyEquivalent",), "SwiftUI.Keyboard"),
        ("$s7SwiftUI", ("LazyState",), "SwiftUI.State"),
        ("$s7SwiftUI", ("Bindable",), "SwiftUI.State"),
        ("$s7SwiftUI", ("DynamicProperty",), "SwiftUI.State"),
        ("$s7SwiftUI", ("TransactionKey",), "SwiftUI.State"),
        ("$s7SwiftUI", ("Transaction",), "SwiftUI.State"),
        ("$s7SwiftUI", ("ContainerValue",), "SwiftUI.State"),
        ("$s7SwiftUI", ("PreferenceKey",), "SwiftUI.State"),
        ("$s7SwiftUI", ("TraitKey",), "SwiftUI.State"),
        ("$s7SwiftUI", ("TimeDataSource",), "SwiftUI.State"),
        ("$s7SwiftUI", ("Font",), "SwiftUI.TextOrSubviews"),
        ("$s7SwiftUI", ("TextAttribute",), "SwiftUI.TextOrSubviews"),
        ("$s7SwiftUI", ("Text",), "SwiftUI.TextOrSubviews"),
        ("$s7SwiftUI", ("AttributedTextFormatting",), "SwiftUI.TextOrSubviews"),
        ("$s7SwiftUI", ("TextInputFormattingControlPlacement",), "SwiftUI.TextOrSubviews"),
        ("$s7SwiftUI", ("Accessibility",), "SwiftUI.View"),
        ("$s7SwiftUI", ("ModifiedContent",), "SwiftUI.View"),
        ("$s7SwiftUI", ("WindowGroup",), "SwiftUI.View"),
        ("$s7SwiftUI", ("SafeAreaPaddingModifier",), "SwiftUI.View"),
        ("$s7SwiftUI", ("GroupElementsOfContent",), "SwiftUI.View"),
        ("$s7SwiftUI", ("_Task",), "SwiftUI.View"),
        ("$s7SwiftUI", ("ForEach",), "SwiftUI.Controls"),
        ("$s7SwiftUI", ("Button",), "SwiftUI.Controls"),
        ("$s7SwiftUI", ("Section",), "SwiftUI.Controls"),
        ("$s7SwiftUI", ("SpacerSizing",), "SwiftUI.Controls"),
        ("$s7SwiftUI", ("PaletteControlGroupStyle",), "SwiftUI.Controls"),
        ("$s7SwiftUI", ("Image",), "SwiftUI.Controls"),
        ("$s7SwiftUI", ("Table",), "SwiftUI.Controls"),
        ("$s7SwiftUI", ("ContentMarginPlacement",), "SwiftUI.Scroll"),
        ("$s7SwiftUI", ("ContainerBackgroundPlacement",), "SwiftUI.Scroll"),
        ("$s7SwiftUI", ("LayoutDirectionBehavior",), "SwiftUI.Layout"),
    ),
    "UIKit": (
        ("$s5UIKit", ("UITrait",), "UIKit.Traits"),
        ("$s5UIKit", ("UIMutableTraits",), "UIKit.Traits"),
        ("$s5UIKit", ("UITraitOverrides",), "UIKit.Traits"),
        ("$s5UIKit", ("UIContentView",), "UIKit.ContentConfiguration"),
        ("$s5UIKit", ("UIContentConfiguration",), "UIKit.ContentConfiguration"),
        ("$s5UIKit", ("UICellConfigurationState",), "UIKit.ContentConfiguration"),
        ("$s5UIKit", ("UIConfigurationColorTransformer",), "UIKit.ContentConfiguration"),
        ("$s5UIKit", ("UIPointer",), "UIKit.Pointer"),
        ("$s5UIKit", ("DiffableDataSource",), "UIKit.Diffable"),
        ("$s5UIKit", ("NSDiffableDataSourceSnapshot",), "UIKit.Diffable"),
        ("$s5UIKit", ("UIBackgroundConfiguration",), "UIKit.ListContent"),
        ("$s5UIKit", ("UIListContentConfiguration",), "UIKit.ListContent"),
        ("$s5UIKit", ("IndexPath",), "UIKit.IndexPath"),
        ("$s10Foundation", ("IndexPath",), "UIKit.IndexPath"),
        ("$sSo15UIBarButtonItem", ("UIBarButtonItem",), "UIKit.Menu"),
        ("$sSo6UIMenu", ("UIMenu",), "UIKit.Menu"),
        ("$sSo8UIAction", ("UIAction",), "UIKit.Menu"),
    ),
    "Foundation": (
        ("$s10Foundation", ("FormatStyle",), "Foundation.Format"),
        ("$s10Foundation", ("DiscreteFormatStyle",), "Foundation.Format"),
        ("$s10Foundation", ("AnchoredRelativeFormatStyle",), "Foundation.Format"),
        ("$s10Foundation", ("URL",), "Foundation.URL"),
        ("$s10Foundation", ("URLComponents",), "Foundation.URL"),
        ("$s10Foundation", ("JSONDecoder",), "Foundation.JSON"),
        ("$s10Foundation", ("AttributedString",), "Foundation.Text"),
        ("$s10Foundation", ("String",), "Foundation.Text"),
    ),
    "libswiftCore": (
        ("$s", ("RangeSet",), "SwiftCore.RangeSet"),
        ("$s", ("Never",), "SwiftCore.Never"),
        ("swift_", ("swift_getExtendedFunctionTypeMetadata",), "SwiftCore.RuntimeFunctions"),
        ("swift_", ("swift_willThrowTypedImpl",), "SwiftCore.RuntimeFunctions"),
        ("$s", ("StaticArrayStorage",), "SwiftCore.Array"),
        ("$s", ("ContiguousArray",), "SwiftCore.Array"),
        ("$s", ("ArrayBuffer",), "SwiftCore.Array"),
        ("$s", ("makeUnique",), "SwiftCore.Array"),
        ("$s", ("createNewBuffer",), "SwiftCore.Array"),
        ("$s", ("appendElement",), "SwiftCore.Array"),
        ("$s", ("getElementSlowPath",), "SwiftCore.Array"),
        ("$s", ("String",), "SwiftCore.String"),
        ("$s", ("Unicode",), "SwiftCore.String"),
        ("$s", ("_validate",), "SwiftCore.String"),
    ),
}

# Family reported when a symbol carries the library's own mangled prefix but no
# rule in FAMILY_RULES matches it.
FAMILY_DEFAULTS = {
    "SwiftUI": "SwiftUI.Other",
    "UIKit": "UIKit.Other",
    "Foundation": "Foundation.Other",
    "libswiftCore": "SwiftCore.Other",
}

# Mangled prefix each library's own Swift symbols start with.
LIBRARY_PREFIXES = {
    "SwiftUI": "$s7SwiftUI",
    "UIKit": "$s5UIKit",
    "Foundation": "$s10Foundation",
    "libswiftCore": "$ss",
}


def family(library, symbol):
    for prefix, markers, name in FAMILY_RULES.get(library, ()):
        if symbol.startswith(prefix) and all(marker in symbol for marker in markers):
            return name
    if symbol.startswith(LIBRARY_PREFIXES.get(library, "")):
        return FAMILY_DEFAULTS[library]
    if library == "libswiftCore" and symbol.startswith("swift_"):
        return library
    return library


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


def sdk_stub_names(sdk: Path, relative: str):
    """Quoted symbol names exported by a TAPI stub of the given SDK."""
    path = sdk / relative
    if not path.exists():
        return set()
    text = path.read_text(errors="replace")
    return set(re.findall(r"'(_[^'\s]+)'", text))


def sdk_overlay_stages(requirements, sdk: Path):
    """For requirements whose library is UIKit, mark whether the symbol is
    exported by the Swift UIKit overlay of this SDK (libswiftUIKit.tbd).
    Symbols present there are not missing from the platform; the import is
    bound to UIKit while the implementation lives in another image, which is
    a `binding_target` rather than a missing API."""
    overlay = sdk_stub_names(sdk, "usr/lib/swift/libswiftUIKit.tbd")
    core = sdk_stub_names(sdk, "usr/lib/swift/libswiftCore.tbd")
    for entry in requirements:
        if entry["library"] != "UIKit" or entry["stage"] != "unclassified":
            continue
        name = "_" + entry["symbol"].lstrip("_")
        if name in overlay:
            entry["stage"] = "binding_target"
            entry["provider_hint"] = "libswiftUIKit.dylib"
        elif name in core:
            entry["stage"] = "binding_target"
            entry["provider_hint"] = "libswiftCore.dylib"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", default=str(RESEARCH / "claude-requirements.json"))
    parser.add_argument("--sdk", default=os.environ.get(
        "OMNIKIT_SDK", str(Path.home() / ".cache/omnikit-theos/sdks/iPhoneOS16.5.sdk")))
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
                        "family": family(library, symbol),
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
                    "family": family(library, symbol),
                    "adapters": owners,
                })

    sdk_overlay_stages(requirements, Path(args.sdk))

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
        "family_counts": {},
        "family_summary": {},
    }
    counts = document["counts"]
    family_counts = document["family_counts"]
    family_summary = document["family_summary"]
    for entry in requirements:
        key = f'{entry["library"]}:{entry["requirement"]}:{entry["stage"]}'
        counts[key] = counts.get(key, 0) + 1
        family_counts[entry["family"]] = family_counts.get(entry["family"], 0) + 1
        summary = family_summary.setdefault(entry["family"], {
            "total": 0,
            "strong": 0,
            "weak": 0,
            "stages": {},
        })
        summary["total"] += 1
        summary[entry["requirement"]] += 1
        stages = summary["stages"]
        stages[entry["stage"]] = stages.get(entry["stage"], 0) + 1
    counts["missing_images"] = len(missing_images)

    Path(args.output).write_text(json.dumps(document, indent=2) + "\n")
    print(json.dumps(counts, indent=2, sort_keys=True))
    print(json.dumps(family_counts, indent=2, sort_keys=True))
    print(json.dumps(family_summary, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
