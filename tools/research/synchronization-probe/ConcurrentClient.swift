import Synchronization
import Dispatch
final class Counter: @unchecked Sendable {
    let value = Mutex<Int>(0)
}
let counter = Counter()
DispatchQueue.concurrentPerform(iterations: 8) { _ in
    for _ in 0..<10000 {
        counter.value.withLock { $0 += 1 }
    }
}
let result = counter.value.withLock { $0 }
precondition(result == 80000)
print("PASS: mutex concurrent counter 80000")
