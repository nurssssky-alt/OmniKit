import os
import tempfile
import unittest
from pathlib import Path

from verify_result import CLIENTS, EXPECTED, verify

PASS_CONTENT = "PASS · effects transition arrays stress combined".encode("utf-8")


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

    def _rejects(self, data: bytes) -> None:
        before = self._write("before", b"irrelevant", mtime=1000.0)
        after = self._write("after", data, mtime=2000.0)
        with self.assertRaises((ValueError, OSError)):
            verify(before, after)

    def test_expected_text_is_exact_and_unterminated(self):
        self.assertEqual(EXPECTED, PASS_CONTENT)
        self.assertFalse(EXPECTED.endswith(b"\n"))
        self.assertEqual(EXPECTED.decode("utf-8"), "PASS · effects transition arrays stress combined")

    def test_returns_normally_on_newer_exact_match(self):
        before = self._write("before", b"irrelevant", mtime=1000.0)
        after = self._write("after", PASS_CONTENT, mtime=2000.0)
        verify(before, after)

    def test_raises_on_equal_mtime(self):
        before = self._write("before", b"irrelevant", mtime=1000.0)
        after = self._write("after", PASS_CONTENT, mtime=1000.0)
        with self.assertRaises((ValueError, OSError)):
            verify(before, after)

    def test_raises_on_older_after_mtime(self):
        before = self._write("before", b"irrelevant", mtime=2000.0)
        after = self._write("after", PASS_CONTENT, mtime=1000.0)
        with self.assertRaises((ValueError, OSError)):
            verify(before, after)

    def test_raises_on_mismatch_with_newer_after(self):
        before = self._write("before", b"irrelevant", mtime=1000.0)
        after = self._write("after", b"FAIL something else", mtime=2000.0)
        with self.assertRaises((ValueError, OSError)):
            verify(before, after)

    def test_raises_on_trailing_newline(self):
        self._rejects(PASS_CONTENT + b"\n")

    def test_raises_on_partial_client_coverage(self):
        for count in range(len(CLIENTS)):
            with self.subTest(clients=CLIENTS[:count]):
                partial = "PASS · " + " ".join(CLIENTS[:count])
                self._rejects(partial.encode("utf-8"))

    def test_raises_on_prior_single_client_text(self):
        self._rejects(b"PASS \xc2\xb7 807 bytes matched")
        self._rejects(b"PASS \xc2\xb7 effects")

    def test_raises_on_reordered_clients(self):
        reordered = (CLIENTS[1], CLIENTS[0], *CLIENTS[2:])
        self._rejects(("PASS · " + " ".join(reordered)).encode("utf-8"))

    def test_raises_on_empty_result(self):
        self._rejects(b"")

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
