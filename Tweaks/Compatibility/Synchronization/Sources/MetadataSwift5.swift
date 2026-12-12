import Darwin

// Swift 5.8 cannot express the noncopyable/raw-layout declarations used by
// Synchronization's current interface. This fallback preserves the nominal
// metadata names and models the stored-field layouts for copyable values.
// Keep it experimental; it does not encode Swift 6 noncopyable constraints.

public protocol AtomicRepresentable {
    associatedtype AtomicRepresentation
    static func encodeAtomicRepresentation(_ value: Self) -> AtomicRepresentation
    static func decodeAtomicRepresentation(_ storage: AtomicRepresentation) -> Self
}

@frozen
public struct _Atomic8BitStorage {
    public var _storage: Int8
}

@frozen
public struct _Atomic16BitStorage {
    public var _storage: Int16
}

@frozen
public struct _Atomic32BitStorage {
    public var _storage: Int32
}

@frozen
public struct _Atomic64BitStorage {
    public var _storage: Int64
}

@frozen
public struct _Cell<Value> {
    @usableFromInline internal var value: Value
}

@frozen
public struct Atomic<Value: AtomicRepresentable> {
    @usableFromInline internal var storage: Value.AtomicRepresentation
}

@frozen
public struct _MutexHandle {
    @usableFromInline internal let value: _Cell<os_unfair_lock>
}

@frozen
public struct Mutex<Value> {
    @usableFromInline internal let handle: _MutexHandle
    @usableFromInline internal let value: _Cell<Value>
}
