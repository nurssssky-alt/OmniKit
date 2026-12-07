#!/usr/bin/env python3
"""Redirect two imports in the locally built, unsigned research client only."""
import pathlib
import struct
import sys

path = pathlib.Path(sys.argv[1]).resolve()
if path not in {pathlib.Path('/tmp/omnikit-static-combined/client').resolve(), pathlib.Path('/tmp/omnikit-swift-redirection/client-system').resolve()}:
    raise SystemExit('Only the locally built research client may be modified')
data = bytearray(path.read_bytes())
u32 = lambda p: struct.unpack_from('<I', data, p)[0]
if len(data) < 32 or u32(0) != 0xFEEDFACF:
    raise SystemExit('Expected arm64 Mach-O')
count, size = struct.unpack_from('<II', data, 16)
end, pos, deps, fixups, first_section = 32 + size, 32, [], None, len(data)
if end > len(data):
    raise SystemExit('Invalid header')
for _ in range(count):
    kind, length = struct.unpack_from('<II', data, pos)
    if length < 8 or pos + length > end:
        raise SystemExit('Invalid command')
    if kind in (0xc, 0x80000018, 0x8000001f, 0x80000023):
        deps.append(bytes(data[pos + 24:pos + length]).split(b'\0')[0])
    if kind == 0x80000034:
        fixups = struct.unpack_from('<II', data, pos + 8)
    if kind == 0x19:
        nsects = u32(pos + 64)
        if 72 + 80 * nsects > length:
            raise SystemExit('Invalid sections')
        for i in range(nsects):
            section_offset = u32(pos + 72 + i * 80 + 48)
            if section_offset:
                first_section = min(first_section, section_offset)
    pos += length
if pos != end or not fixups or len(deps) >= 127:
    raise SystemExit('Unsupported dependencies')
name = b'@rpath/libOmniKitStaticBridge.dylib\0'
command_size = (24 + len(name) + 7) & ~7
if end + command_size > first_section or any(data[end:end + command_size]):
    raise SystemExit('Insufficient empty header space')
base, length = fixups
if base + length > len(data) or length < 28:
    raise SystemExit('Invalid fixups')
version, _, imports, symbols, nimports, fmt, sfmt = struct.unpack_from('<7I', data, base)
if version or fmt != 1 or sfmt or imports + nimports * 4 > length or symbols >= length:
    raise SystemExit('Unsupported imports')
targets = {b'_$ss20__StaticArrayStorageCN', b'_$sSa10FoundationE19_bridgeToObjectiveCSo7NSArrayCyF'}
found = set()
for i in range(nimports):
    loc = base + imports + i * 4
    entry = u32(loc)
    start = base + symbols + (entry >> 9)
    if start >= base + length:
        raise SystemExit('Invalid name offset')
    stop = data.find(b'\0', start, base + length)
    if stop < 0:
        raise SystemExit('Invalid name')
    symbol = bytes(data[start:stop])
    if symbol in targets:
        old = entry & 0xff
        if not 0 < old <= len(deps) or deps[old - 1] != (b'/usr/lib/swift/libswiftCore.dylib' if symbol.startswith(b'_$ss20') else b'/System/Library/Frameworks/Foundation.framework/Foundation'):
            raise SystemExit('Unexpected source library')
        struct.pack_into('<I', data, loc, (entry & ~0xff) | (len(deps) + 1))
        found.add(symbol)
if found != targets:
    raise SystemExit('Missing target imports')
command = struct.pack('<6I', 0xc, command_size, 24, 2, 0, 0) + name
command += b'\0' * (command_size - len(command))
data[end:end + command_size] = command
struct.pack_into('<II', data, 16, count + 1, size + command_size)
path.write_bytes(data)
