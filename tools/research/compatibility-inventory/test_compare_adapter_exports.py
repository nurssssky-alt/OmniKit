import unittest
from compare_adapter_exports import parse_imports


class ImportTests(unittest.TestCase):
    def test_strong_import_takes_precedence_over_weak_duplicate(self):
        text = """__DATA __got 0x1 bind ptr 0 libExample _present weak_import
__DATA __got 0x2 bind ptr 0 libExample _present
__DATA __got 0x3 bind ptr 0 libExample _optional weak_import
__DATA __got 0x4 bind ptr 0 other _ignored
"""
        self.assertEqual(parse_imports(text, "libExample"), {"_present": False, "_optional": True})


if __name__ == "__main__":
    unittest.main()
