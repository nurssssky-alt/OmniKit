"""Localize every global symbol of a Mach-O object except the listed exports.

The Swift 5.8 objects that back the libCore carrier (StringValidate.o,
specializations.o, figure.o, storage.o) each carry a set of extra global
symbols: `@_silgen_name` helpers, the `$sSb22_builtinBooleanLiteral`/`$sSi*`
stdlib copies the compiler emitted into the primary file, Swift 5.8's
`_symbolic*` metadata and `___swift_reflection_version`. Linking several of
them for one dylib collides on those shared names (`_$ss23_ContiguousArrayStorageCfD`,
`_$sSp12deinitialize5countSvSi_tF`, ...), and the carrier must export only
its exact list.

Two fixes in one pass:

- clear N_PEXT on the listed exports so ld64 will export them;
- turn every other definition (N_SECT) into a local symbol (N_SECT, no
  N_EXT) so it cannot collide with the neighboring objects and is not
  visible outside the carrier.

Undefined symbols and the listed exports are untouched.
"""

import struct
import sys


def localize(obj_path, exports_path):
    names = {line.strip() for line in open(exports_path) if line.strip()}
    data = bytearray(open(obj_path, "rb").read())
    ncmds = struct.unpack_from("<I", data, 16)[0]
    offset = 32
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, offset)
        if cmd == 2:  # LC_SYMTAB
            symoff, nsyms, stroff, _ = struct.unpack_from("<IIII", data, offset + 8)
            for i in range(nsyms):
                field = symoff + i * 16
                strx, ntype, sect, desc, value = struct.unpack_from("<IBBHQ", data, field)
                end = data.index(b"\0", stroff + strx)
                name = data[stroff + strx:end].decode()
                if name in names:
                    if ntype & 0x10:  # N_PEXT: ld64 refuses to export it
                        ntype &= ~0x10
                elif (ntype & 0x0E) == 0x0E and (ntype & 0x01):  # N_SECT and N_EXT
                    ntype &= ~0x01  # make the extra definition local
                else:
                    continue
                struct.pack_into("<IBBHQ", data, field, strx, ntype, sect, desc, value)
            break
        offset += cmdsize
    open(obj_path, "wb").write(data)


if __name__ == "__main__":
    localize(sys.argv[1], sys.argv[2])
