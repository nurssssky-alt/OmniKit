import lldb

def redirect(frame, bp_loc, internal_dict):
    process = frame.GetThread().GetProcess()
    error = lldb.SBError()
    pointer = frame.FindRegister('r9').GetValueAsUnsigned()
    data = process.ReadMemory(pointer, len(b'_omnikit_new\0'), error)
    if not error.Success() or data != b'_omnikit_new\0':
        return False
    if frame.FindRegister('r8').GetValueAsUnsigned() != 1:
        return False
    if not frame.FindRegister('r8').SetValueFromCString('0xfffffffe'):
        print('FAIL ordinal write')
        return True
    print('Redirected owned fixture import to flat lookup')
    return False
