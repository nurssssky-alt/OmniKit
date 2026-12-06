import Synchronization
import Dispatch
final class Counter: @unchecked Sendable {
    let value = Mutex<Int>(0)
}
enum ProbeError: Error { case expected }
let counter = Counter()
do {
    try counter.value.withLock { value in
        value = 5
        throw ProbeError.expected
    }
    fatalError("Expected the closure error")
} catch ProbeError.expected {
    precondition(counter.value.withLock { $0 } == 5)
    counter.value.withLock { $0 = 0 }
}
let locked = DispatchSemaphore(value: 0)
let release = DispatchSemaphore(value: 0)
let finished = DispatchSemaphore(value: 0)
DispatchQueue.global().async {
    counter.value.withLock { _ in
        locked.signal()
        release.wait()
    }
    finished.signal()
}
precondition(locked.wait(timeout: .now() + 5) == .success)
precondition(counter.value.withLockIfAvailable { $0 } == nil)
release.signal()
precondition(finished.wait(timeout: .now() + 5) == .success)
precondition(counter.value.withLockIfAvailable { $0 } == 0)
DispatchQueue.concurrentPerform(iterations: 8) { _ in
    for _ in 0..<10000 {
        counter.value.withLock { $0 += 1 }
    }
}
let result = counter.value.withLock { $0 }
precondition(result == 80000)
print("PASS: mutex concurrent counter 80000")
