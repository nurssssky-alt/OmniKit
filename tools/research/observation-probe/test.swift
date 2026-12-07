import Observation
import Foundation
import Dispatch
#if os(iOS) && OMNIKIT_TEST_COUNTERS
@_silgen_name("_omnikit_observation_live_locks")
func observationLiveLocks() -> Int
#endif

final class Model: Observable, @unchecked Sendable {
    let registrar = ObservationRegistrar()
    private var valueStorage = 0
    private var otherStorage = 0

    var value: Int {
        get { registrar.access(self, keyPath: \.value); return valueStorage }
        set { registrar.withMutation(of: self, keyPath: \.value) { valueStorage = newValue } }
    }

    var other: Int {
        get { registrar.access(self, keyPath: \.other); return otherStorage }
        set { registrar.withMutation(of: self, keyPath: \.other) { otherStorage = newValue } }
    }
}

let model = Model()
var valueNotifications = 0
var otherNotifications = 0
var valueAtNotification = -1
withObservationTracking { _ = model.value } onChange: {
    valueAtNotification = model.value
    valueNotifications += 1
}
withObservationTracking { _ = model.other } onChange: { otherNotifications += 1 }
model.other = 9
precondition(valueNotifications == 0 && otherNotifications == 1, "unrelated property triggered observation")
model.value = 42
precondition(valueNotifications == 1 && valueAtNotification == 0, "observation did not fire before mutation")
model.value = 43
model.other = 10
precondition(valueNotifications == 1 && otherNotifications == 1, "observation was not one-shot")
precondition(model.value == 43 && model.other == 10, "mutation was lost")
enum TestError: Error { case expected }
var thrownNotifications = 0
withObservationTracking { _ = model.value } onChange: { thrownNotifications += 1 }
do {
    try model.registrar.withMutation(of: model, keyPath: \.value) { throw TestError.expected }
    preconditionFailure("throwing mutation unexpectedly succeeded")
} catch TestError.expected {
    precondition(thrownNotifications == 1 && model.value == 43, "throwing mutation was mishandled")
} catch {
    preconditionFailure("unexpected error: \(error)")
}

let nested = Model()
var outerNotifications = 0
var innerNotifications = 0
withObservationTracking {
    _ = nested.value
    withObservationTracking { _ = nested.other } onChange: { innerNotifications += 1 }
} onChange: { outerNotifications += 1 }
nested.other = 3
precondition(outerNotifications == 1 && innerNotifications == 1, "nested observation did not propagate")
nested.value = 4
precondition(outerNotifications == 1 && innerNotifications == 1, "nested observation was not one-shot")

final class LocalCount: @unchecked Sendable { var value = 0 }
let failuresLock = NSLock()
var failures = 0
DispatchQueue.concurrentPerform(iterations: 128) { iteration in
    let local = Model()
    let count = LocalCount()
    withObservationTracking { _ = local.value } onChange: { count.value += 1 }
    local.value = iteration
    if count.value != 1 || local.value != iteration {
        failuresLock.lock()
        failures += 1
        failuresLock.unlock()
    }
}
precondition(failures == 0, "thread-local observations interfered")

final class LockedCount: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = 0
    func increment() { lock.lock(); storage += 1; lock.unlock() }
    var value: Int { lock.lock(); defer { lock.unlock() }; return storage }
}
let shared = Model()
let sharedCount = LockedCount()
// All concurrent accesses only read; the single mutation happens after the group completes.
DispatchQueue.concurrentPerform(iterations: 128) { _ in
    withObservationTracking { _ = shared.value } onChange: { sharedCount.increment() }
}
shared.value = 42
precondition(sharedCount.value == 128, "concurrent registrations were lost")
#if os(iOS) && OMNIKIT_TEST_COUNTERS
let baselineLocks = observationLiveLocks()
for iteration in 0..<1000 {
    autoreleasepool {
        let local = Model()
        let count = LocalCount()
        withObservationTracking { _ = local.value } onChange: { count.value += 1 }
        if iteration.isMultiple(of: 2) {
            local.value = 1
            precondition(count.value == 1, "lifecycle test observation failed")
        }
    }
}
precondition(observationLiveLocks() == baselineLocks, "observation lock resources did not return to baseline")
print("PASS: properties, timing, nested, throw, TLS, concurrent registration and lock lifecycle")
#else
print("PASS: properties, timing, nested, throw, TLS and concurrent registration")
#endif
