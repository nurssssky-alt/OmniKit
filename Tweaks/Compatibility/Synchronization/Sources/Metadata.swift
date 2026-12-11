import Darwin

public protocol AtomicRepresentable {
    associatedtype AtomicRepresentation: BitwiseCopyable
    static func encodeAtomicRepresentation(_ value: consuming Self) -> AtomicRepresentation
    static func decodeAtomicRepresentation(_ storage: consuming AtomicRepresentation) -> Self
}

@frozen @_alignment(1)
public struct _Atomic8BitStorage {
    public var _storage: Int8
}

@frozen @_alignment(2)
public struct _Atomic16BitStorage {
    public var _storage: Int16
}

@frozen @_alignment(4)
public struct _Atomic32BitStorage {
    public var _storage: Int32
}

@frozen @_alignment(8)
public struct _Atomic64BitStorage {
    public var _storage: Int64
}

@frozen @_alignment(16)
@available(iOS 18.0, *)
public struct _Atomic128BitStorage {
    public var _storage: Int128
}

@frozen @_rawLayout(like: Value)
public struct _Cell<Value: ~Copyable>: ~Copyable {}

@frozen @_rawLayout(like: Value.AtomicRepresentation) @_staticExclusiveOnly
public struct Atomic<Value: AtomicRepresentable>: ~Copyable {}

@frozen @_staticExclusiveOnly
public struct _MutexHandle: ~Copyable {
    @usableFromInline internal let value: _Cell<os_unfair_lock>
}

@frozen @_staticExclusiveOnly
public struct Mutex<Value: ~Copyable>: ~Copyable {
    @usableFromInline internal let handle: _MutexHandle
    @usableFromInline internal let value: _Cell<Value>
}
