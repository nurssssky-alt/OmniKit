"""Check the staged git index against the repository layout rules.

Run from the repository root with ``python3 tests/repository/check_layout.py``.
"""

from __future__ import annotations

import os
import subprocess
import sys

ROOT_FILES = {
    ".gitignore", "AGENTS.md", "README.md", "Makefile",
    "Package.swift", "OmniKit.plist", "control",
}
ROOT_DIRS = {".github", "Tweaks", "docs", "layout", "tests", "tools"}
SUFFIXES = (".pyc", ".pyo", ".o", ".a", ".deb", ".ipa", ".dylib", ".DS_Store")
SEGMENTS = {"__pycache__", ".theos", "packages"}
SUFFIX_DIRS = (".app",)


def _generated(path):
    parts = path.split("/")
    if parts[-1].endswith(SUFFIXES):
        return True
    return any(p in SEGMENTS or p.endswith(SUFFIX_DIRS) for p in parts)


def _tree(parts):
    """True for <dir>/<area>/<file...> with every part non-empty."""
    return len(parts) >= 3 and all(parts)


def _ok(path):
    if _generated(path):
        return False
    parts = path.split("/")
    if len(parts) == 1:
        return parts[0] in ROOT_FILES
    head, rest = parts[0], parts[1:]
    if head not in ROOT_DIRS:
        return False
    if head == "Tweaks":
        if rest[0] in ("Compatibility", "InstallFixes"):
            return _tree(rest)
        return rest[0] == "Settings" and len(rest) >= 2 and all(rest)
    if head == "tools":
        return rest[0] == "research" and _tree(rest)
    if head == "docs":
        return rest[0] == "research" and _tree(parts)
    return _tree(parts)


def violations(paths: list[str]) -> list[str]:
    """Return offending repository-relative paths in index order."""
    return [path for path in paths if not _ok(path)]


def staged_paths() -> list[str]:
    out = subprocess.run(
        ["git", "ls-files", "--full-name", "-z"],
        check=True, stdout=subprocess.PIPE,
    ).stdout
    return [os.fsdecode(p) for p in out.split(b"\0") if p]


def main(argv: list[str]) -> int:
    bad = violations(argv[1:] or staged_paths())
    for path in bad:
        print(path)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
