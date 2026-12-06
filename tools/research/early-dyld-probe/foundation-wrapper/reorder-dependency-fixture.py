#!/usr/bin/env python3
"""Remove a prepared adapter dependency, then append it to the owned fixture."""
import pathlib
import struct
import sys

path = pathlib.Path(sys.argv[1]).resolve()
if path != pathlib.Path('/tmp/omnikit-foundation-redirect/probe').resolve():
    raise SystemExit('Only the locally built fixture may be modified')
data = bytearray(path.read_bytes())
u32 = lambda pos: struct.unpack_from('<I', data, pos)[0]
if len(data) < 32 or u32(0) != 0xFEEDFACF:
    raise SystemExit('Expected 64-bit little-endian Mach-O')
count, size = struct.unpack_from('<II', data, 16)
end, pos, commands, fixups = 32 + size, 32, [], None
if end > len(data):
    raise SystemExit('Invalid load commands')
for _ in range(count):
    if pos + 8 > end:
        raise SystemExit('Truncated load commands')
    kind, length = struct.unpack_from('<II', data, pos)
    if length < 8 or pos + length > end:
        raise SystemExit('Invalid load command')
    cmd = bytes(data[pos:pos + length])
    commands.append((kind, cmd))
    if kind == 0x80000034:
        fixups = struct.unpack_from('<II', cmd, 8)
    pos += length
if pos != end or not fixups:
    raise SystemExit('Missing fixups')
indices = [i for i, (kind, cmd) in enumerate(commands) if kind == 12]
if len(indices) != 5:
    raise SystemExit('Unexpected dependency count')
first = indices[0]
if not commands[first][1][24:].startswith(b'@rpath/OmniKitFoundation.dylib\0'):
    raise SystemExit('Unexpected first dependency')
base, length = fixups
if base + length > len(data) or length < 28:
    raise SystemExit('Invalid fixups range')
version, _, imports, symbols, nimports, fmt, sfmt = struct.unpack_from('<7I', data, base)
if version or fmt != 1 or sfmt or imports + 4 * nimports > length or symbols >= length:
    raise SystemExit('Unsupported import format')
for index in range(nimports):
    entry_pos = base + imports + index * 4
    entry = u32(entry_pos)
    ordinal = entry & 0xff
    start = base + symbols + (entry >> 9)
    if start >= base + length:
        raise SystemExit('Invalid name offset')
    stop = data.find(b'\0', start, base + length)
    if stop < 0:
        raise SystemExit('Unterminated symbol')
    name = data[start:stop]
    if ordinal == 1:
        if name != b'_omnikit_foundation_probe':
            raise SystemExit('Unexpected adapter import')
        replacement = 5
    elif 1 < ordinal <= 5:
        replacement = ordinal - 1
    else:
        raise SystemExit('Unexpected ordinal')
    struct.pack_into('<I', data, entry_pos, (entry & ~0xff) | replacement)
adapter = commands.pop(first)
commands.append(adapter)
new_commands = b''.join(cmd for _, cmd in commands)
if len(new_commands) != size:
    raise SystemExit('Command size changed')
data[32:end] = new_commands
path.write_bytes(data)
