import contextlib
import io
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch
import inventory


class ImportTests(unittest.TestCase):
    def test_strong_and_weak_imports_are_not_conflated(self):
        output = """\
__DATA_CONST __got 0x100 bind ptr 0 Foundation _$s10FoundationStrong (weak_import)
__DATA_CONST __got 0x108 bind ptr 0 Foundation _$s10FoundationStrong
__DATA_CONST __got 0x110 bind ptr 0 Foundation _$s10FoundationWeak (weak_import)
__DATA_CONST __got 0x118 bind ptr 0 UIKit _OBJC_CLASS_$_UIView
__DATA_CONST __got 0x120 bind ptr 0 OtherLibrary _ignored
"""
        with patch.object(inventory.subprocess, "check_output", return_value=output):
            result = inventory.imports("/fixture")
        self.assertEqual(result["Foundation"], {"$s10FoundationStrong": False, "$s10FoundationWeak": True})
        self.assertEqual(result["UIKit"], {"OBJC_CLASS_$_UIView": False})
        self.assertEqual(result["SwiftUI"], {})

    def test_objdump_failure_is_not_reported_as_an_empty_inventory(self):
        with patch.object(inventory.subprocess, "check_output", side_effect=inventory.subprocess.CalledProcessError(1, "objdump")):
            with self.assertRaises(inventory.subprocess.CalledProcessError):
                inventory.imports("/fixture")

    def test_global_match_does_not_hide_unresolved_library_binding(self):
        fake_script = MagicMock()
        fake_script.exports_sync.preload.return_value = True
        fake_script.exports_sync.check.return_value = ["symbol"]
        fake_script.exports_sync.global_.return_value = [{"symbol": "symbol", "module": "libswiftUIKit.dylib"}]
        fake_session = MagicMock()
        fake_session.create_script.return_value = fake_script
        fake_device = MagicMock()
        fake_device.attach.return_value = fake_session
        fake_manager = MagicMock()
        fake_manager.add_remote_device.return_value = fake_device
        with tempfile.TemporaryDirectory() as folder:
            binary = Path(folder) / "fixture"
            binary.write_bytes(b"fixture")
            output = Path(folder) / "result.json"
            argv = ["inventory.py", "--macho", str(binary), "--pid", "123", "--output", str(output), "--compare-global"]
            dependencies = {name: {} for name in inventory.LIBRARIES}
            dependencies["UIKit"] = {"symbol": False}
            with patch.object(inventory, "imports", return_value=dependencies), \
                    patch.object(inventory.frida, "get_device_manager", return_value=fake_manager), \
                    patch("sys.argv", argv), contextlib.redirect_stdout(io.StringIO()):
                inventory.main()
            report = json.loads(output.read_text())
            self.assertEqual(report["libraries"]["UIKit"]["unresolved_strong"], ["symbol"])
            self.assertEqual(report["libraries"]["UIKit"]["found_globally"], [{"symbol": "symbol", "module": "libswiftUIKit.dylib"}])
            self.assertTrue(report["overlays_loaded"]["libswiftUIKit"])

    def test_library_failure_is_reported_as_incomplete(self):
        fake_script = MagicMock()
        fake_script.exports_sync.check.side_effect = inventory.frida.RPCException("dlopen failed")
        fake_session = MagicMock()
        fake_session.create_script.return_value = fake_script
        fake_device = MagicMock()
        fake_device.attach.return_value = fake_session
        fake_manager = MagicMock()
        fake_manager.add_remote_device.return_value = fake_device
        with tempfile.TemporaryDirectory() as folder:
            binary = Path(folder) / "fixture"
            binary.write_bytes(b"fixture")
            output = Path(folder) / "result.json"
            argv = ["inventory.py", "--macho", str(binary), "--pid", "123", "--output", str(output)]
            dependencies = {name: {} for name in inventory.LIBRARIES}
            dependencies["Foundation"] = {"symbol": False}
            with patch.object(inventory, "imports", return_value=dependencies), \
                    patch.object(inventory.frida, "get_device_manager", return_value=fake_manager), \
                    patch("sys.argv", argv), contextlib.redirect_stdout(io.StringIO()):
                with self.assertRaisesRegex(SystemExit, "incomplete"):
                    inventory.main()
            report = json.loads(output.read_text())
            self.assertEqual(report["libraries"]["Foundation"]["error"], "dlopen failed")
            self.assertEqual(report["pid"], 123)
            self.assertEqual(len(report["input_sha256"]), 64)
            fake_script.exports_sync.cleanup.assert_called_once()
            fake_session.detach.assert_called_once()


if __name__ == "__main__":
    unittest.main()
