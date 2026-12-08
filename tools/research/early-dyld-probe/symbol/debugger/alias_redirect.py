import lldb
import os
import sys
from pathlib import Path
sys.path.insert(0, os.path.dirname(__file__))
from fixture_exports import availability

def redirect(frame, bp_loc, internal_dict):
    process = frame.GetThread().GetProcess()
    error = lldb.SBError()
    data = process.ReadMemory(frame.FindRegister('r9').GetValueAsUnsigned(), len(b'_omnikit_new\0'), error)
    if not error.Success() or data != b'_omnikit_new\0' or frame.FindRegister('r8').GetValueAsUnsigned() != 1:
        return False
    # Only inspect dylibs in the locally created test directory.
    provider = os.environ.get('OMNIKIT_TEST_PROVIDER')
    if not provider:
        print('FAIL fixture provider unavailable')
        return True
    status = availability(provider, '_omnikit_new', os.path.dirname(provider))
    if status is True:
        print('Using existing fixture export')
        return False
    if status is None:
        print('Preserving fixture import: provider availability uncertain')
        return False
    # The fixture knows its entire inserted-image list. Do not select an
    # alias when this bounded list contains another provider or is incomplete.
    inserted = os.environ.get('OMNIKIT_TEST_INSERTED', '').split(':')
    expected = os.environ.get('OMNIKIT_TEST_ALIAS_PROVIDER')
    if not expected or not all(inserted):
        print('Preserving fixture import: alias provider uncertain')
        return False
    matches = []
    for image in inserted:
        found = availability(image, '_omnikit_compat_new', os.path.dirname(provider))
        if found is None:
            print('Preserving fixture import: alias provider uncertain')
            return False
        if found:
            matches.append(Path(image).resolve())
    if matches != [Path(expected).resolve()]:
        print('Preserving fixture import: alias provider uncertain')
        return False
    alias = b'_omnikit_compat_new\0'
    address = process.AllocateMemory(len(alias), lldb.ePermissionsReadable | lldb.ePermissionsWritable, error)
    if not error.Success():
        print('FAIL alias allocation', error)
        return True
    if process.WriteMemory(address, alias, error) != len(alias) or not error.Success():
        print('FAIL alias write', error)
        return True
    if not frame.FindRegister('r9').SetValueFromCString(hex(address)) or not frame.FindRegister('r8').SetValueFromCString('0xfffffffe'):
        print('FAIL register write')
        return True
    print('Redirected owned fixture import to namespaced alias')
    return False
