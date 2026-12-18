#!/usr/bin/env python3
"""Link the locally built research client and redirect its two SwiftCore imports.

The input is the plain arm64 object file built from client.c, not a linked
executable. This script links it with ld64.lld against the binding-gate stubs so
that the client's SwiftCore names are recorded as chained-fixup imports of
/usr/lib/swift/libswiftCore.dylib, then appends an LC_LOAD_DYLIB for
@rpath/libOmniKitCore.dylib and re-points the target SwiftCore imports at the
new dependency. Both target symbols are rebound when present; the production
client only calls swift_getTypeByMangledNameInContext2, so an input naming
neither is rejected. Every other import, including
swift_getTypeByMangledNameInContext, stays bound to libswiftCore.

Usage: redirect-client-fixture.py <client.o> <output-executable>
"""
import os
import pathlib
import struct
import subprocess
import sys

if len(sys.argv) != 3:
    raise SystemExit(
        'Usage: redirect-client-fixture.py <client.o> <output-executable>')

source = pathlib.Path(sys.argv[1]).resolve()
output = pathlib.Path(sys.argv[2]).resolve()
if source != pathlib.Path('/tmp/omnikit-redirect-read/client.o').resolve():
    raise SystemExit('Only /tmp/omnikit-redirect-read/client.o may be linked')

here = pathlib.Path(__file__).resolve().parent
newstub = here / 'sdk-stub/usr/lib/swift/libswiftCore.tbd'
sdk = pathlib.Path(os.environ.get(
    'SDK', os.path.expanduser('~/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk')))
sysstub = sdk / 'usr/lib/swift/libswiftCore.tbd'
ld64_lld = os.environ.get('LD64_LLD', 'ld64.lld')
if not source.is_file() or not newstub.is_file() or not sysstub.is_file():
    raise SystemExit('Missing client object or SwiftCore stubs')

# By default ld64.lld emits LC_DYLD_CHAINED_FIXUPS for arm64 executables. The
# augmented stub makes client.o's newer SwiftCore name resolvable while the
# system stub keeps every recorded import bound to /usr/lib/swift/libswiftCore.
link = [ld64_lld, '-arch', 'arm64', '-platform_version', 'ios', '16.0', '16.5',
        '-syslibroot', str(sdk), str(source), str(newstub), str(sysstub),
        '-lSystem', '-lobjc', '-o', str(output)]
subprocess.run(link, check=True)

data = bytearray(output.read_bytes())
u32 = lambda offset: struct.unpack_from('<I', data, offset)[0]
if len(data) < 32 or u32(0) != 0xFEEDFACF:
    raise SystemExit('Expected arm64 Mach-O executable')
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
if b'@rpath/libOmniKitCore.dylib' in deps:
    raise SystemExit('Output already names libOmniKitCore')

# The client object names libswiftCore for the target symbols it imports, so an
# executable importing neither is the wrong input. Either one alone is enough:
# the production client only calls swift_getTypeByMangledNameInContext2.
targets = {
    b'_swift_getTypeByMangledNameInContext2': b'/usr/lib/swift/libswiftCore.dylib',
    b'_swift_getTypeByMangledNameInContextInMetadataState2':
        b'/usr/lib/swift/libswiftCore.dylib',
}
base, length = fixups
if base + length > len(data) or length < 28:
    raise SystemExit('Invalid fixups')
version, _, imports, symbols, nimports, fmt, sfmt = struct.unpack_from(
    '<7I', data, base)
if version or fmt != 1 or sfmt or imports + nimports * 4 > length or symbols >= length:
    raise SystemExit('Unsupported imports')
names = []
for i in range(nimports):
    entry = u32(base + imports + i * 4)
    start = base + symbols + (entry >> 9)
    if start >= base + length:
        raise SystemExit('Invalid name offset')
    stop = data.find(b'\0', start, base + length)
    if stop < 0:
        raise SystemExit('Invalid name')
    names.append(bytes(data[start:stop]))

# Only the client object names libswiftCore for its SwiftCore imports, so a link
# that names none of the target symbols is the wrong input.
present = [symbol for symbol in targets if symbol in names]
if not present:
    raise SystemExit('Input imports neither target symbol')
name = b'@rpath/libOmniKitCore.dylib\0'
command_size = (24 + len(name) + 7) & ~7
if end + command_size > first_section or any(data[end:end + command_size]):
    raise SystemExit('Insufficient empty header space')
new_ordinal = len(deps) + 1
rebound = []
for i in range(nimports):
    loc = base + imports + i * 4
    entry = u32(loc)
    symbol = names[i]
    if symbol not in targets:
        continue
    old = entry & 0xff
    if not 0 < old <= len(deps) or deps[old - 1] != targets[symbol]:
        raise SystemExit('Unexpected source library for ' + symbol.decode())
    struct.pack_into('<I', data, loc, (entry & ~0xff) | new_ordinal)
    rebound.append(symbol)
if len(rebound) != len(present):
    raise SystemExit('Target import was not rebound to libOmniKitCore')
command = struct.pack('<6I', 0xc, command_size, 24, 2, 0, 0) + name
command += b'\0' * (command_size - len(command))
data[end:end + command_size] = command
struct.pack_into('<II', data, 16, count + 1, size + command_size)
output.write_bytes(data)
