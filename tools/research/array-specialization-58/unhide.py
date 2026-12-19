"""Clear N_PEXT on the exported symbols of one Mach-O object.

Swift 5.8 marks some @_silgen_name definitions with private extern linkage,
which ld64 refuses to export even when they are on the exported list. ld64
has no flag to undo that bit, so the object is rewritten before linking.
"""

import struct
import sys


def clear(obj_path, exports_path):
    names = {line.strip() for line in open(exports_path) if line.strip()}
    data = bytearray(open(obj_path, "rb").read())
    ncmds = struct.unpack_from("<I", data, 16)[0]
    offset = 32
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, offset)
        if cmd == 2:
            symoff, nsyms, stroff, _ = struct.unpack_from("<IIII", data, offset + 8)
            for i in range(nsyms):
                field = symoff + i * 16
                strx, ntype, sect, desc, value = struct.unpack_from("<IBBHQ", data, field)
                end = data.index(b"\0", stroff + strx)
                name = data[stroff + strx:end].decode()
                if name in names and ntype & 0x10:
                    struct.pack_into("<IBBHQ", data, field, strx,
                                     ntype & ~0x10, sect, desc, value)
            break
        offset += cmdsize
    open(obj_path, "wb").write(data)


if __name__ == "__main__":
    clear(sys.argv[1], sys.argv[2])
