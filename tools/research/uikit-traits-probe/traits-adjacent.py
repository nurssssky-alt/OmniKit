#!/usr/bin/env python3
"""Group the 79 unclassified UIKit strong requirements of Claude by what they
are (Swiss style: demangle and match). Prints the clusters."""
import collections
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]


def main() -> int:
    doc = json.loads((ROOT / "docs/research/claude-requirements.json").read_text())
    rows = [r["symbol"] for r in doc["requirements"]
            if r["library"] == "UIKit" and r["stage"] == "unclassified"]
    out = subprocess.run(["swift-demangle"], input="\n".join(rows) + "\n",
                         capture_output=True, text=True, check=True).stdout.splitlines()
    clusters = collections.Counter()
    others = []
    for line in out:
        if "Trait" in line or "trait" in line:
            clusters["traits"] += 1
        elif "LayoutRegion" in line or "ReservedRegion" in line:
            clusters["layout/reserved region"] += 1
        elif "UICornerRadius" in line or "UICornerConfiguration" in line:
            clusters["corner configuration"] += 1
        elif "UIUpdate" in line:
            clusters["UIUpdateLink"] += 1
        elif "Glass" in line:
            clusters["glass effect"] += 1
        elif "UITab" in line:
            clusters["UITab"] += 1
        elif "Accessibility" in line:
            clusters["accessibility"] += 1
        else:
            clusters["other"] += 1
            others.append(line)
    print(f"unclassified UIKit strong: {len(rows)}")
    for k, v in clusters.most_common():
        print(f"{v:4d} {k}")
    for o in others:
        print("  other:", o[:120])
    return 0


if __name__ == "__main__":
    sys.exit(main())
