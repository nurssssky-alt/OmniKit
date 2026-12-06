import Synchronization
import Darwin

@_cdecl("omnikit_synchronization_test")
public func omnikitSynchronizationTest() -> Int32 {
    fputs("mutex:entry\n", stderr)
    let value = Mutex<Int>(0)
    fputs("mutex:created\n", stderr)
    value.withLock { $0 += 1 }
    fputs("mutex:first-lock\n", stderr)
    value.withLock { $0 += 41 }
    fputs("mutex:second-lock\n", stderr)
    let matched = value.withLock { $0 == 42 }
    fputs("mutex:read-complete\n", stderr)
    return matched ? 1 : 0
}
