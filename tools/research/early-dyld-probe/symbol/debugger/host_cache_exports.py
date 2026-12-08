"""Read-only export lookup for a known UUID in the local macOS dyld cache.

This is a research utility, not a provider identity check during app launch.
"""
import re
import subprocess

_UUID = re.compile(r'^\s*([0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12})\s*$', re.MULTILINE)
_EXPORT = re.compile(r'^\s*0x[0-9a-fA-F]+\s+(\S+)\s*$')


def availability(path, symbol, expected_uuid):
    """Return True, False, or None when this local-cache lookup is uncertain."""
    try:
        def read(option):
            return subprocess.check_output(['xcrun', 'dyld_info', option, path], text=True, stderr=subprocess.PIPE, timeout=30)
        uuid_output = read('-uuid')
        matches = _UUID.findall(uuid_output)
        if len(matches) != 1 or matches[0].lower() != expected_uuid.lower():
            return None
        details = read('-exports')
        if '-exports:' not in details:
            return None
        lines = details.splitlines()
        for line in lines:
            match = _EXPORT.match(line)
            if match and match.group(1) == symbol:
                return True
        # Missing symbols require complete knowledge of all reexport paths.
        linked = read('-linked_dylibs').lower()
        if '-linked_dylibs:' not in linked:
            return None
        if any('reexport' in line or 're-export' in line for line in (details + linked).lower().splitlines()):
            return None
        return False
    except (OSError, subprocess.SubprocessError, ValueError, AttributeError):
        return None
