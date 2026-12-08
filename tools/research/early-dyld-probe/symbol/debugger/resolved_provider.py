import lldb
import os
import sys
import re
import subprocess
sys.path.insert(0, os.path.dirname(__file__))
from fixture_route import redirect_fixture
from macho_uuid import image_uuid

result_slot = 0
state = 0

def redirect(frame, bp_loc, internal_dict):
    global result_slot, state
    process = frame.GetThread().GetProcess()
    error = lldb.SBError()
    name = b'_omnikit_new\0'
    data = process.ReadMemory(frame.FindRegister('r9').GetValueAsUnsigned(), len(name), error)
    if not error.Success() or data != name or frame.FindRegister('r8').GetValueAsUnsigned() != 1:
        return False
    result_slot = frame.FindRegister('rdi').GetValueAsUnsigned()
    state = frame.FindRegister('rcx').GetValueAsUnsigned()
    redirect_fixture(frame, '_omnikit_new', '_omnikit_compat_new')
    if frame.FindRegister('r8').GetValueAsUnsigned() != 0xfffffffe:
        print('FAIL routing setup')
        return True
    print('STOP_FOR_RESOLUTION')
    return True

def _verify_result(frame):
    target = frame.GetThread().GetProcess().GetTarget()
    error = lldb.SBError()
    data = frame.GetThread().GetProcess().ReadMemory(result_slot, 8, error)
    if error.Fail() or len(data) != 8:
        raise RuntimeError('cannot read result')
    loader = int.from_bytes(data, 'little')
    xs = target.FindFunctions('dyld4::Loader::path', lldb.eFunctionNameTypeAuto)
    if xs.GetSize() != 1:
        raise RuntimeError('path method lookup failed')
    addr = xs.GetContextAtIndex(0).GetSymbol().GetStartAddress().GetLoadAddress(target)
    expr = f'(const char*)((const char*(*)(void*,void*)){addr:#x})((void*){loader:#x},(void*){state:#x})'
    val = frame.EvaluateExpression(expr)
    if val.GetError().Fail():
        raise RuntimeError(str(val.GetError()))
    path = frame.GetThread().GetProcess().ReadCStringFromMemory(val.GetValueAsUnsigned(), 512, error)
    if error.Fail():
        raise RuntimeError('path read failed')
    expected = os.environ.get('OMNIKIT_TEST_ALIAS_PROVIDER')
    if not expected or os.path.realpath(path) != os.path.realpath(expected):
        print('PROVIDER_REJECTED')
        frame.GetThread().GetProcess().Kill()
        return
    load = target.FindFunctions('dyld4::Loader::loadAddress', lldb.eFunctionNameTypeAuto)
    if load.GetSize() != 1:
        raise RuntimeError('loadAddress method lookup failed')
    method = load.GetContextAtIndex(0).GetSymbol().GetStartAddress().GetLoadAddress(target)
    result = frame.EvaluateExpression(f'(void*)((void*(*)(void*,void*)){method:#x})((void*){loader:#x},(void*){state:#x})')
    if result.GetError().Fail():
        raise RuntimeError('cannot determine provider load address')
    actual_uuid = image_uuid(frame.GetThread().GetProcess(), result.GetValueAsUnsigned())
    output = subprocess.check_output(['xcrun', 'dyld_info', '-uuid', expected], text=True, stderr=subprocess.PIPE, timeout=30)
    ids = re.findall(r'^\s*([0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12})\s*$', output, re.MULTILINE)
    if not actual_uuid or len(ids) != 1 or actual_uuid.lower() != ids[0].lower():
        raise RuntimeError('provider UUID mismatch or unavailable')
    print('PROVIDER_IDENTITY_VERIFIED')


def print_result(frame):
    try:
        _verify_result(frame)
    except Exception as error:
        print('PROVIDER_REJECTED', str(error))
        frame.GetThread().GetProcess().Kill()


def swap_fixture_file_if_requested():
    replacement = os.environ.get('OMNIKIT_TEST_REPLACEMENT')
    if replacement:
        os.replace(replacement, os.environ['OMNIKIT_TEST_ALIAS_PROVIDER'])
        print('FIXTURE_FILE_REPLACED')
