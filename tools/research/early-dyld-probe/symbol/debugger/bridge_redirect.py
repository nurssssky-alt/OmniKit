import lldb

def redirect(frame, bp_loc, internal_dict):
    p = frame.GetThread().GetProcess()
    error = lldb.SBError()
    original = b'_$sSa10FoundationE19_bridgeToObjectiveCSo7NSArrayCyF\0'
    data = p.ReadMemory(frame.FindRegister('r9').GetValueAsUnsigned(), len(original), error)
    if not error.Success() or data != original or frame.FindRegister('r8').GetValueAsUnsigned() != 1:
        return False
    alias = b'_omnikit_bridge\0'
    address = p.AllocateMemory(len(alias), lldb.ePermissionsReadable | lldb.ePermissionsWritable, error)
    if not error.Success() or p.WriteMemory(address, alias, error) != len(alias) or not error.Success():
        print('FAIL alias memory')
        return True
    if not frame.FindRegister('r9').SetValueFromCString(hex(address)) or not frame.FindRegister('r8').SetValueFromCString('0xfffffffe'):
        print('FAIL registers')
        return True
    print('Redirected owned Foundation bridge')
    return False
