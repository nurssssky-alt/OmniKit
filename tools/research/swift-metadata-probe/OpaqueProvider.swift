public protocol ProbeProtocol { func number() -> Int }
public struct ProbeValue: ProbeProtocol { public func number() -> Int { 42 }; public init() {} }
@inline(never) public func makeProbe() -> some ProbeProtocol { ProbeValue() }
