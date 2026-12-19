#!/usr/bin/env python3
"""Check how many Claude requirements are *exported* by the iPhoneOS 16.5 SDK
TAPI stubs of SwiftUI / libswiftUIKit / Foundation / UIKit. Run:
    python3 sdk-presence.py [sdk-path]"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
SDK = Path(sys.argv[1]) if len(sys.argv) > 1 else (
    Path.home() / ".cache/omnikit-theos/sdks/iPhoneOS16.5.sdk")


def stub_symbols(path: Path):
    if not path.exists():
        return set()
    return set(re.findall(r"'(_[^']+)'", path.read_text(errors="replace")))


def main() -> int:
    doc = json.loads((ROOT / "docs/research/claude-requirements.json").read_text())
    stubs = {
        "SwiftUI.framework": SDK / "System/Library/Frameworks/SwiftUI.framework/SwiftUI.tbd",
        "libswiftUIKit": SDK / "usr/lib/swift/libswiftUIKit.tbd",
        "libswiftFoundation": SDK / "usr/lib/swift/libswiftFoundation.tbd",
        "UIKit.framework": SDK / "System/Library/Frameworks/UIKit.framework/UIKit.tbd",
        "Foundation.framework": SDK / "System/Library/Frameworks/Foundation.framework/Foundation.tbd",
        "libswiftCore": SDK / "usr/lib/swift/libswiftCore.tbd",
    }
    syms = {k: stub_symbols(v) for k, v in stubs.items()}
    rows = doc["requirements"]
    print(f"{'library':12} {'stub':24} {'found':>6} {'of':>6}")
    for lib in ("SwiftUI", "UIKit", "Foundation", "libswiftCore"):
        lib_rows = [r for r in rows if r["library"] == lib]
        for name in stubs:
            n = sum(1 for r in lib_rows if ("_" + r["symbol"].lstrip("_")) in syms[name])
            if n:
                print(f"{lib:12} {name:24} {n:6} {len(lib_rows):6}")
        # not in any stub
        all_syms = set().union(*syms.values())
        n = sum(1 for r in lib_rows if ("_" + r["symbol"].lstrip("_")) not in all_syms)
        print(f"{lib:12} {'(in no 16.5 stub)':24} {n:6} {len(lib_rows):6}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
