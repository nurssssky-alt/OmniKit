import os
import tempfile
import unittest
from pathlib import Path

from verify_result import verify

PASS_CONTENT = "PASS · 807 bytes matched".encode("utf-8")


class TestVerifyResult(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.root = Path(self._tmp.name)

    def _write(self, rel: str, data: bytes, mtime: float) -> Path:
        p = self.root / rel
        p.write_bytes(data)
        os.utime(p, (mtime, mtime))
        return p

    def test_returns_normally_on_newer_exact_match(self):
        before = self._write("before", b"irrelevant", mtime=1000.0)
        after = self._write("after", PASS_CONTENT, mtime=2000.0)
        verify(before, after)

    def test_raises_on_equal_mtime(self):
        before = self._write("before", b"irrelevant", mtime=1000.0)
        after = self._write("after", PASS_CONTENT, mtime=1000.0)
        with self.assertRaises((ValueError, OSError)):
            verify(before, after)

    def test_raises_on_mismatch_with_newer_after(self):
        before = self._write("before", b"irrelevant", mtime=1000.0)
        after = self._write("after", b"FAIL something else", mtime=2000.0)
        with self.assertRaises((ValueError, OSError)):
            verify(before, after)

    def test_raises_on_trailing_newline(self):
        before = self._write("before", b"irrelevant", mtime=1000.0)
        after = self._write("after", PASS_CONTENT + b"\n", mtime=2000.0)
        with self.assertRaises((ValueError, OSError)):
            verify(before, after)

    def test_raises_when_before_missing(self):
        before = self.root / "before"
        after = self._write("after", PASS_CONTENT, mtime=2000.0)
        with self.assertRaises((ValueError, OSError)):
            verify(before, after)

    def test_raises_when_after_missing(self):
        before = self._write("before", b"irrelevant", mtime=1000.0)
        after = self.root / "after"
        with self.assertRaises((ValueError, OSError)):
            verify(before, after)


if __name__ == "__main__":
    unittest.main()