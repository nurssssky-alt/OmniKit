"""tbd_exports() must treat TAPI ``reexports`` entries as exported symbols.

``libSystem.B.tbd`` lists ``_bzero``, ``_memcpy`` and ``_memset`` under
``reexports`` (they come from libsystem_platform). Only reading ``exports``
turned them into zero-data stubs in the libSystem.B carrier, so every call
jumped into __const and died with SIGILL.
"""

import importlib.util
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
SCRIPT = ROOT / "tools" / "research" / "ordinal-patch-probe" / "auto-carriers.py"

SAMPLE = """--- !tapi-tbd
tbd-version:     4
targets:         [ arm64-ios ]
install-name:    '/usr/lib/libSystem.B.dylib'
exports:
  - targets:         [ arm64-ios ]
    symbols:         [ _malloc, _free ]
reexports:
  - targets:         [ arm64-ios ]
    symbols:         [ _bzero, _memcpy, _memset ]
...
"""


def load_module():
    spec = importlib.util.spec_from_file_location("auto_carriers", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class TbdReexports(unittest.TestCase):
    def test_reexports_are_exports(self):
        module = load_module()
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "libSystem.B.tbd"
            path.write_text(SAMPLE, encoding="utf-8")
            exports = module.tbd_exports(str(path))
        self.assertIn("_malloc", exports)
        self.assertIn("_bzero", exports)
        self.assertIn("_memcpy", exports)
        self.assertIn("_memset", exports)

    def test_unknown_symbol_is_still_missing(self):
        module = load_module()
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "libSystem.B.tbd"
            path.write_text(SAMPLE, encoding="utf-8")
            exports = module.tbd_exports(str(path))
        self.assertNotIn("_not_in_tbd", exports)


if __name__ == "__main__":
    unittest.main()
