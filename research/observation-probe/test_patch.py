import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


PATCH = Path(__file__).with_name("patch-locking.py")
FIXTURE = '''func _lockUnlock(_: UnsafeRawPointer)
final private class LockedBuffer: ManagedBuffer<State, UnsafeRawPointer> { }
        header.pointee.deinitialize()
'''


class LockPatchTests(unittest.TestCase):
    def test_patches_both_buffer_lifetimes_without_touching_input(self):
        with tempfile.TemporaryDirectory() as folder:
            source, output = Path(folder) / "input", Path(folder) / "output"
            source.write_text(FIXTURE)
            subprocess.run([sys.executable, PATCH, source, output], check=True)
            result = output.read_text()
            self.assertEqual(source.read_text(), FIXTURE)
            self.assertIn('func _lockDestroy(_: UnsafeRawPointer)', result)
            self.assertIn('_lockDestroy(UnsafeRawPointer($0))', result)
            self.assertIn('_lockDestroy(UnsafeRawPointer(lock))', result)

    def test_rejects_unexpected_or_ambiguous_upstream(self):
        with tempfile.TemporaryDirectory() as folder:
            source, output = Path(folder) / "input", Path(folder) / "output"
            source.write_text(FIXTURE + FIXTURE)
            result = subprocess.run([sys.executable, PATCH, source, output], capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("unexpected upstream", result.stderr)
            self.assertFalse(output.exists())


if __name__ == "__main__":
    unittest.main()
