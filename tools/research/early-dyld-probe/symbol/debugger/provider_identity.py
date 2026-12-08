"""Read dyld's selected provider in one owned macOS x86_64 fixture.

Calls private dyld functions inside the debuggee; never use with apps/devices.
"""
import os
import struct
import sys
import uuid
import lldb

sys.path.insert(0, os.path.dirname(__file__))
from host_cache_exports import availability


def stop(frame, bp_loc, internal_dict):
    process = frame.GetThread().GetProcess()
    error = lldb.SBError()
    name = b'_swift_getTypeByMangledNameInContext2\0'
    data = process.ReadMemory(frame.FindRegister('r9').GetValueAsUnsigned(), len(name), error)
    return error.Success() and data == name and frame.FindRegister('r8').GetValueAsUnsigned() == 1


def inspect(frame):
    process = frame.GetThread().GetProcess()
    target = process.GetTarget()
    state = frame.FindRegister('rcx').GetValueAsUnsigned()
    requester = frame.FindRegister('rsi').GetValueAsUnsigned()
    ordinal = frame.FindRegister('r8').GetValueAsUnsigned()
    if ordinal != 1:
        raise RuntimeError('unexpected fixture dependency ordinal')

    def symbol(name):
        matches = target.FindFunctions(name, lldb.eFunctionNameTypeAuto)
        candidates = []
        for index in range(matches.GetSize()):
            sym = matches.GetContextAtIndex(index).GetSymbol()
            if sym.IsValid() and sym.GetName().startswith(name + '('):
                candidates.append(sym.GetStartAddress().GetLoadAddress(target))
        if len(candidates) != 1 or candidates[0] == lldb.LLDB_INVALID_ADDRESS:
            raise RuntimeError('private dyld symbol not found uniquely: ' + name)
        return candidates[0]

    def evaluate(expression):
        options = lldb.SBExpressionOptions()
        options.SetIgnoreBreakpoints(True)
        options.SetTimeoutInMicroSeconds(5000000)
        value = frame.EvaluateExpression(expression, options)
        if not value.IsValid() or value.GetError().Fail():
            raise RuntimeError('private dyld expression failed: ' + str(value.GetError()))
        return value.GetValueAsUnsigned()

    dependent = symbol('dyld4::Loader::dependent')
    path_method = symbol('dyld4::Loader::path')
    address_method = symbol('dyld4::Loader::loadAddress')
    loader = evaluate(f'(void*)((void*(*)(void*,void*,unsigned,void*)){dependent:#x})((void*){requester:#x},(void*){state:#x},0,(void*)0)')
    if not loader:
        raise RuntimeError('no dependent loader')
    path_address = evaluate(f'(void*)((void*(*)(void*,void*)){path_method:#x})((void*){loader:#x},(void*){state:#x})')
    image = evaluate(f'(void*)((void*(*)(void*,void*)){address_method:#x})((void*){loader:#x},(void*){state:#x})')
    error = lldb.SBError()
    path = process.ReadCStringFromMemory(path_address, 512, error)
    if error.Fail() or path != '/usr/lib/swift/libswiftCore.dylib':
        raise RuntimeError('unexpected provider path')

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
    if not image_uuid or availability(path, '_swift_getTypeByMangledNameInContext2', image_uuid) is not True:
        raise RuntimeError('provider UUID or export did not match local cache')
    print('PASS: early dyld provider UUID matches local cache export')
