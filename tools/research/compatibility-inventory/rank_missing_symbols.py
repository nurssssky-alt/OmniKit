#!/usr/bin/env python3
"""Rank strong unresolved symbol names by the reports in which they occur."""

import argparse
from collections import defaultdict
import json
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reports", nargs="+", type=Path)
    args = parser.parse_args()
    occurrences = defaultdict(set)
    for report in args.reports:
        data = json.loads(report.read_text())
        for library, details in data["libraries"].items():
            for symbol in details["unresolved_strong"]:
                occurrences[(library, symbol)].add(report.name)
    for (library, symbol), reports in sorted(
        occurrences.items(), key=lambda item: (-len(item[1]), item[0])
    ):
        print(f"{len(reports)}\t{library}\t{symbol}\t{','.join(sorted(reports))}")


if __name__ == "__main__":
    main()
