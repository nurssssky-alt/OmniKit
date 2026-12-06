import Synchronization
import Darwin
import Dispatch

private final class ConcurrentCounter: @unchecked Sendable {
    let value = Mutex<Int>(0)
}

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
    guard matched else { return 0 }
    let wideValue = Mutex<UInt64>(7)
    wideValue.withLock { $0 += 35 }
    guard wideValue.withLock({ $0 == 42 }) else { return 0 }
    let booleanValue = Mutex<Bool>(false)
    booleanValue.withLock { $0 = true }
    guard booleanValue.withLock({ $0 }) else { return 0 }
    let textValue = Mutex<String>("before")
    textValue.withLock { $0 = "after" }
    guard textValue.withLock({ $0 == "after" }) else { return 0 }
    let listValue = Mutex<[Int]>([])
    listValue.withLock { $0.append(42) }
    guard listValue.withLock({ $0.count == 1 && $0[0] == 42 }) else { return 0 }
    let counter = ConcurrentCounter()
    DispatchQueue.concurrentPerform(iterations: 8) { _ in
        for _ in 0..<1_000 { counter.value.withLock { $0 += 1 } }
    }
    return counter.value.withLock { $0 == 8_000 } ? 1 : 0
}
