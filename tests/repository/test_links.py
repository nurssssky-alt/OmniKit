"""Check that relative local inline markdown link targets exist."""

import re
import subprocess
import unittest
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[2]
LINK = re.compile(r"(?<!!)\[[^\]]*\]\(([^)]+)\)")
FENCE = re.compile(r"```.*?```|`[^`\n]*`", re.S)
SKIP = ("http://", "https://", "mailto:", "#", "<", "...")


def markdown_files():
    out = subprocess.run(
        ["git", "ls-files", "-z"], cwd=ROOT, capture_output=True, check=True
    ).stdout
    return [
        Path(name) for name in out.decode().split("\0")
        if name.endswith(".md") and (ROOT / name).is_file()
    ]


class LinkTargets(unittest.TestCase):
    def test_relative_links_exist(self):
        missing = []
        for rel in markdown_files():
            text = (ROOT / rel).read_text(encoding="utf-8", errors="replace")
            text = FENCE.sub("", text)
            for target in LINK.findall(text):
                target = unquote(target.split()[0]).split("#")[0].strip()
                if not target or target.startswith(SKIP) or "{{" in target:
                    continue
                if not (ROOT / rel).parent.joinpath(target).exists():
                    missing.append(f"{rel}: {target}")
        self.assertEqual([], missing)


if __name__ == "__main__":
    unittest.main()
