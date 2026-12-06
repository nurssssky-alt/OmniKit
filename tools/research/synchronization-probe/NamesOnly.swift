public protocol AtomicRepresentable {
    associatedtype AtomicRepresentation: BitwiseCopyable
    static func encodeAtomicRepresentation(_ value: consuming Self) -> AtomicRepresentation
    static func decodeAtomicRepresentation(_ storage: consuming AtomicRepresentation) -> Self
}
@frozen @_alignment(8) public struct _Atomic64BitStorage {
    public var storage: UInt64
}
@frozen @_alignment(4) public struct _Atomic32BitStorage {
    public var storage: UInt32
}
@frozen @_rawLayout(like: Value) public struct _Cell<Value: ~Copyable>: ~Copyable {}
@frozen @_rawLayout(like: Value.AtomicRepresentation) @_staticExclusiveOnly public struct Atomic<Value: AtomicRepresentable>: ~Copyable {}
@frozen @_staticExclusiveOnly public struct Mutex<Value: ~Copyable>: ~Copyable {
    public let handle: UInt32
    public let value: _Cell<Value>
}
