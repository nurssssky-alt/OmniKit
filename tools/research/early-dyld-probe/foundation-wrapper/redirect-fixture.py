#!/usr/bin/env python3
"""Rewrite one prearranged load command in the locally built research fixture only."""
import pathlib
import struct
import sys

path = pathlib.Path(sys.argv[1]).resolve()
if path != pathlib.Path('/tmp/omnikit-foundation-redirect/probe').resolve():
    raise SystemExit('Only the locally built test fixture may be modified')
data = bytearray(path.read_bytes())
if len(data) < 32 or struct.unpack_from('<I', data)[0] != 0xFEEDFACF:
    raise SystemExit('Expected a 64-bit little-endian Mach-O fixture')
command_count, command_bytes = struct.unpack_from('<II', data, 16)
end = 32 + command_bytes
if end > len(data):
    raise SystemExit('Invalid load-command region')
old = b'/System/Library/Frameworks/Foundation.framework/Foundation\0'
new = b'@rpath/OmniKitFoundation.dylib\0'
offset = 32
matches = []
for _ in range(command_count):
    if offset + 8 > end:
        raise SystemExit('Truncated load command')
    command, size = struct.unpack_from('<II', data, offset)
    if size < 8 or offset + size > end:
        raise SystemExit('Invalid load command size')
    if command == 12 and size >= 24 + len(old) and data[offset + 24:offset + 24 + len(old)] == old:
        matches.append(offset + 24)
    offset += size
if offset != end or len(matches) != 2:
    raise SystemExit(f'Expected exactly two Foundation commands; found {len(matches)}')
start = matches[0]
data[start:start + len(old)] = new + b'\0' * (len(old) - len(new))
path.write_bytes(data)
