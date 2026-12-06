import OpaqueProbe
@inline(never) func consume<T: ProbeProtocol>(_ value: T) -> Int { value.number() }
precondition(consume(makeProbe()) == 42)
print("PASS: opaque conformance")
