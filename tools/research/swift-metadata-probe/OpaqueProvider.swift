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
public protocol SecondProtocol { func tag() -> Int }
extension SecondProtocol { public func tag() -> Int { 9 } }
public struct SecondValue: SecondProtocol { public init() {} }
@inline(never) public func makeSecond() -> some SecondProtocol { SecondValue() }
public struct ConditionalBox<T> {
    let value: T
    public init(_ value: T) { self.value = value }
}
extension ConditionalBox: ProbeProtocol where T: Equatable {
    public func number() -> Int { 7 }
}
@inline(never) public func makeConditionalConforming() -> some ProbeProtocol { ConditionalBox(5) }
public struct NotEquatable: SecondProtocol { public init() {} }
