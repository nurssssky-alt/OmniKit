public protocol ProbeProtocol { func number() -> Int }
public struct ProbeValue: ProbeProtocol { public func number() -> Int { 42 }; public init() {} }
@inline(never) public func makeProbe() -> some ProbeProtocol { ProbeValue() }
public struct GenericProbe<T: Collection>: ProbeProtocol {
    let value: T
    public init(_ value: T) { self.value = value }
    public func number() -> Int { value.count }
}
@inline(never) public func makeGenericProbe<T: Collection>(_ value: T) -> some ProbeProtocol {
    GenericProbe(value)
}
