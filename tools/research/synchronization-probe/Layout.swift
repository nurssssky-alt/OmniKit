import Synchronization
func report<T: ~Copyable>(_ name: String, _ type: T.Type) {
 print("\(name) \(MemoryLayout<T>.size) \(MemoryLayout<T>.stride) \(MemoryLayout<T>.alignment)")
}
report("cell-int", _Cell<Int>.self)
report("cell-byte", _Cell<UInt8>.self)
report("cell-string", _Cell<String>.self)
report("cell-array", _Cell<[Int]>.self)
report("mutex-int", Mutex<Int>.self)
report("mutex-byte", Mutex<UInt8>.self)
report("mutex-string", Mutex<String>.self)
report("mutex-array", Mutex<[Int]>.self)
