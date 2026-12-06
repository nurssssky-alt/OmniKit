#!/usr/bin/env python3
"""Build baseline and patched owned fixtures with a newly added dependency."""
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
        replacement = 2
    elif 1 < ordinal <= 5:
        replacement = ordinal - 1
    else:
        raise SystemExit('Unexpected ordinal')
    struct.pack_into('<I', data, entry_pos, (entry & ~0xff) | replacement)
adapter = commands.pop(first)
new_commands = b''.join(cmd for _, cmd in commands)
if len(new_commands) + len(adapter[1]) != size:
    raise SystemExit('Unexpected command size')
# First produce a baseline with no adapter command; the marker targets Foundation.
data[32:end] = new_commands + b'\0' * len(adapter[1])
struct.pack_into('<II', data, 16, count - 1, len(new_commands))
baseline = path.with_name('no-adapter')
baseline.write_bytes(data)
baseline.chmod(path.stat().st_mode & 0o777)
# Append a new command in verified empty header padding and redirect one import.
command_end = 32 + len(new_commands)
if any(data[command_end:command_end + len(adapter[1])]):
    raise SystemExit('Insufficient empty load-command space')
data[command_end:command_end + len(adapter[1])] = adapter[1]
struct.pack_into('<II', data, 16, count, size)
for index in range(nimports):
    entry_pos = base + imports + index * 4
    entry = u32(entry_pos)
    start = base + symbols + (entry >> 9)
    stop = data.find(b'\0', start, base + length)
    if data[start:stop] == b'_omnikit_foundation_probe':
        struct.pack_into('<I', data, entry_pos, (entry & ~0xff) | 5)
path.write_bytes(data)
