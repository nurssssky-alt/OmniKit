import lldb
import os
import sys
from pathlib import Path
sys.path.insert(0, os.path.dirname(__file__))
from fixture_exports import availability

def redirect_fixture(frame, source_name, alias_name):
    process = frame.GetThread().GetProcess()
    error = lldb.SBError()
    source = source_name.encode() + b'\0'
    data = process.ReadMemory(frame.FindRegister('r9').GetValueAsUnsigned(), len(source), error)
    if not error.Success() or data != source or frame.FindRegister('r8').GetValueAsUnsigned() != 1:
        return False
    # Only inspect dylibs in the locally created test directory.
    provider = os.environ.get('OMNIKIT_TEST_PROVIDER')
    if not provider:
        print('FAIL fixture provider unavailable')
        return True
    status = availability(provider, source_name, os.path.dirname(provider))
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
        found = availability(image, alias_name, os.path.dirname(provider))
        if found is None:
            print('Preserving fixture import: alias provider uncertain')
            return False
        if found:
            matches.append(Path(image).resolve())
    if matches != [Path(expected).resolve()]:
        print('Preserving fixture import: alias provider uncertain')
        return False
    alias = alias_name.encode() + b'\0'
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
