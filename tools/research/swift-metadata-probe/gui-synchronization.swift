import Synchronization

@_cdecl("omnikit_synchronization_test")
public func omnikitSynchronizationTest() -> Int32 {
    let value = Mutex<Int>(0)
    value.withLock { $0 += 1 }
    value.withLock { $0 += 41 }
    return value.withLock { $0 == 42 } ? 1 : 0
}
