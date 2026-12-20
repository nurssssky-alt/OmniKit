// Swift 5.8 definition of SwiftUI.LazyState: the compiler emits the Swift 6
// mangling `$s7SwiftUI9LazyStateVMa` for `struct LazyState<Value>` in module
// SwiftUI, the type metadata accessor Claude calls.
public struct LazyState<Value> {
    public var wrappedValue: Value
    public init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
}
