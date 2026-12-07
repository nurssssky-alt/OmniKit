import json
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import MagicMock, patch

import check_bundle_paths


class BundlePathTargetTests(unittest.TestCase):
    def test_explicit_pid_selects_only_requested_process(self):
        device = MagicMock()
        device.enumerate_processes.return_value = [
            SimpleNamespace(pid=12, name="appstored"),
            SimpleNamespace(pid=34, name="sleep"),
        ]
        session = device.attach.return_value
        script = session.create_script.return_value
        script.exports_sync.capabilities.return_value = {"shared_cache_api": True, "access_api": True}
        script.exports_sync.inspect.return_value = [{"path": "/usr/lib/example", "shared_cache": False, "accessible": False, "errno": 2}]
        manager = MagicMock()
        manager.add_remote_device.return_value = device
        with tempfile.TemporaryDirectory() as directory:
            inventory = Path(directory) / "inventory.json"
            output = Path(directory) / "output.json"
            inventory.write_text(json.dumps({"bundle_identifier": "test", "images": [{"path": "test", "slices": [{"architecture": "arm64", "dependencies": [{"path": "/usr/lib/example", "attributes": []}]}]}]}))
            arguments = ["check_bundle_paths.py", str(inventory), "--pid", "34", "--output", str(output)]
            with patch.object(sys, "argv", arguments), patch.object(check_bundle_paths.frida, "get_device_manager", return_value=manager):
                check_bundle_paths.main()
            self.assertEqual(json.loads(output.read_text())["process"], "sleep")
        device.attach.assert_called_once_with(34)
        script.unload.assert_called_once()
        session.detach.assert_called_once()


if __name__ == "__main__":
    unittest.main()
