"""Bounded UUID reading for the owned debugger fixtures."""
import lldb
import struct
import uuid


def image_uuid(process, image):
    def read(address, size):
        error = lldb.SBError()
        data = process.ReadMemory(address, size, error)
        if error.Fail() or len(data) != size:
            raise RuntimeError('cannot read provider header')
        return data

    header = read(image, 32)
    magic, _, _, _, count, size, _, _ = struct.unpack('<IiiIIIII', header)
    if magic != 0xFEEDFACF or count > 512 or size > 1_000_000:
        raise RuntimeError('unexpected Mach-O header')
    commands = read(image + 32, size)
    cursor = 0
    image_uuid = None
    for _ in range(count):
        if cursor + 8 > len(commands):
            raise RuntimeError('truncated load command')
        command, length = struct.unpack_from('<II', commands, cursor)
        if length < 8 or cursor + length > len(commands):
            raise RuntimeError('invalid load command')
        if command == 0x1B:
            if length != 24 or image_uuid is not None:
                raise RuntimeError('invalid UUID command')
            image_uuid = str(uuid.UUID(bytes=commands[cursor + 8:cursor + 24]))
        cursor += length
    return image_uuid
