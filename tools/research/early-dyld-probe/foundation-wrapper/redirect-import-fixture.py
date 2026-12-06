#!/usr/bin/env python3
"""Change one chained import ordinal in the prepared owned fixture only."""
import pathlib
import struct
import sys

path = pathlib.Path(sys.argv[1]).resolve()
if path != pathlib.Path('/tmp/omnikit-foundation-redirect/probe').resolve():
    raise SystemExit('Only the locally built fixture may be modified')
ordinal = int(sys.argv[2])
if ordinal not in (1, 3):
    raise SystemExit('Expected adapter ordinal 1 or Foundation ordinal 3')
data = bytearray(path.read_bytes())
u32 = lambda offset: struct.unpack_from('<I', data, offset)[0]
if len(data) < 32 or u32(0) != 0xFEEDFACF:
    raise SystemExit('Expected 64-bit little-endian Mach-O')
end = 32 + u32(20)
if end > len(data):
    raise SystemExit('Invalid load commands')
offset, fixups, dylibs = 32, None, []
for _ in range(u32(16)):
    if offset + 8 > end:
        raise SystemExit('Truncated load command')
    command, size = struct.unpack_from('<II', data, offset)
    if size < 8 or offset + size > end:
        raise SystemExit('Invalid load command')
    if command == 0x80000034:
        fixups = struct.unpack_from('<II', data, offset + 8)
    if command == 12:
        name = bytes(data[offset + 24:offset + size]).split(b'\0', 1)[0]
        dylibs.append(name)
    offset += size
if offset != end or not fixups or len(dylibs) < 3 or dylibs[0] != b'@rpath/OmniKitFoundation.dylib' or dylibs[2] != b'/System/Library/Frameworks/Foundation.framework/Foundation':
    raise SystemExit('Unexpected fixture dependencies')
base, length = fixups
if base + length > len(data) or length < 28:
    raise SystemExit('Invalid chained fixups')
version, _, imports_offset, symbols_offset, count, fmt, symbol_fmt = struct.unpack_from('<7I', data, base)
if version != 0 or fmt != 1 or symbol_fmt != 0 or imports_offset + count * 4 > length or symbols_offset >= length:
    raise SystemExit('Unsupported chained import format')
matches = []
for index in range(count):
    entry_offset = base + imports_offset + index * 4
    entry = u32(entry_offset)
    start = base + symbols_offset + (entry >> 9)
    if start >= base + length:
        raise SystemExit('Invalid symbol name offset')
    stop = data.find(b'\0', start, base + length)
    if stop < 0:
        raise SystemExit('Unterminated symbol name')
    if data[start:stop] == b'_omnikit_foundation_probe':
        matches.append((entry_offset, entry))
if len(matches) != 1 or (matches[0][1] & 0xff) not in (1, 3):
    raise SystemExit('Unexpected target import')
entry_offset, entry = matches[0]
struct.pack_into('<I', data, entry_offset, (entry & ~0xff) | ordinal)
path.write_bytes(data)
