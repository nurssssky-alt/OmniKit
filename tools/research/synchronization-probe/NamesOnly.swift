public protocol AtomicRepresentable {
    associatedtype AtomicRepresentation: BitwiseCopyable
    static func encodeAtomicRepresentation(_ value: consuming Self) -> AtomicRepresentation
    static func decodeAtomicRepresentation(_ storage: consuming AtomicRepresentation) -> Self
}
@frozen @_rawLayout(like: Value) public struct _Cell<Value: ~Copyable>: ~Copyable {}
@frozen @_rawLayout(like: Value.AtomicRepresentation) @_staticExclusiveOnly public struct Atomic<Value: AtomicRepresentable>: ~Copyable {}
@frozen @_staticExclusiveOnly public struct Mutex<Value: ~Copyable>: ~Copyable {
    public let handle: UInt32
    public let value: _Cell<Value>
}
