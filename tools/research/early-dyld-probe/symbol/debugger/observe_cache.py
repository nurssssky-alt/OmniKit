"""Read-only LLDB observation of the owned metadata fixture on macOS x86_64."""
import lldb


def inspect(frame, bp_loc, internal_dict):
    process = frame.GetThread().GetProcess()
    error = lldb.SBError()
    expected = b'_swift_getTypeByMangledNameInContext2\0'
    data = process.ReadMemory(frame.FindRegister('r9').GetValueAsUnsigned(), len(expected), error)
    if not error.Success() or data != expected or frame.FindRegister('r8').GetValueAsUnsigned() != 1:
        return False
    matches = [str(module.GetFileSpec()) for module in process.GetTarget().module_iter()
               if str(module.GetFileSpec()) == '/usr/lib/swift/libswiftCore.dylib']
    print('EARLY_CACHE_IMAGE_REGISTERED' if matches else 'EARLY_CACHE_IMAGE_UNREGISTERED')
    return False
