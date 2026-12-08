import lldb
import os
import subprocess

def redirect(frame, bp_loc, internal_dict):
    process = frame.GetThread().GetProcess()
    error = lldb.SBError()
    data = process.ReadMemory(frame.FindRegister('r9').GetValueAsUnsigned(), len(b'_omnikit_new\0'), error)
    if not error.Success() or data != b'_omnikit_new\0' or frame.FindRegister('r8').GetValueAsUnsigned() != 1:
        return False
    # Only for this owned fixture: inspect its known direct provider on disk.
    # This does not resolve reexports or validate production provider identity.
    provider = os.environ.get('OMNIKIT_TEST_PROVIDER')
    if not provider:
        print('FAIL fixture provider unavailable')
        return True
    try:
        output = subprocess.check_output(['/usr/bin/nm', '-gU', provider], text=True, stderr=subprocess.PIPE)
    except (OSError, subprocess.CalledProcessError) as error:
        print('FAIL fixture provider inspection', error)
        return True
    if any(line.split()[-1:] == ['_omnikit_new'] for line in output.splitlines()):
        print('Using existing fixture export')
        return False
    try:
        load_commands = subprocess.check_output(['/usr/bin/otool', '-l', provider], text=True, stderr=subprocess.PIPE)
    except (OSError, subprocess.CalledProcessError) as error:
        print('FAIL fixture load-command inspection', error)
        return True
    if any(line.strip() == 'cmd LC_REEXPORT_DYLIB' for line in load_commands.splitlines()):
        print('Preserving fixture import: reexports not analyzed')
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
