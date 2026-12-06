import Observation
import Foundation

final class Counter: @unchecked Sendable {
 let lock = NSLock()
 private var storage = 0
 func increment() { lock.lock(); defer { lock.unlock() }; storage += 1 }
 var value: Int { lock.lock(); defer { lock.unlock() }; return storage }
}
@available(iOS 17.0, *)
final class Model: Observable {
 let registrar = ObservationRegistrar()
 var storage = 0
 var otherStorage = 0
 var other: Int {
  get { registrar.access(self, keyPath: \.other); return otherStorage }
  set { registrar.withMutation(of: self, keyPath: \.other) { otherStorage = newValue } }
 }
 var value: Int {
  get { registrar.access(self, keyPath: \.value); return storage }
  set { registrar.withMutation(of: self, keyPath: \.value) { storage = newValue } }
 }
}
@available(iOS 17.0, *)
func exercise() {
 let model = Model()
 let count = Counter()
 withObservationTracking { _ = model.value } onChange: { count.increment() }
 model.other = 9
 precondition(count.value == 0)
 model.value = 42
 model.value = 43
 precondition(count.value == 1 && model.value == 43 && model.other == 9)
 print("observation sdk client passed")
}
@_cdecl("omnikit_observation_test")
public func omnikitObservationTest() -> Int32 {
    exercise()
    return 1
}
