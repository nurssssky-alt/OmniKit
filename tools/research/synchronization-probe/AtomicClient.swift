import Synchronization
import Dispatch
final class Counter: @unchecked Sendable { let value = Atomic<Int>(0) }
let counter = Counter()
DispatchQueue.concurrentPerform(iterations: 8) { _ in
    for _ in 0..<10000 { _ = counter.value.wrappingAdd(1, ordering: .relaxed) }
}
precondition(counter.value.load(ordering: .acquiring) == 80000)
let swapped = counter.value.compareExchange(expected: 80000, desired: 42, ordering: .acquiringAndReleasing)
precondition(swapped.exchanged && swapped.original == 80000)
precondition(counter.value.load(ordering: .relaxed) == 42)
let value32 = Atomic<UInt32>(17)
precondition(value32.exchange(23, ordering: .acquiringAndReleasing) == 17)
precondition(value32.load(ordering: .relaxed) == 23)
print("PASS: atomic concurrent increments and compare-exchange")
