import OpaqueProbe
@inline(never) func consume<T: ProbeProtocol>(_ value: T) -> Int { value.number() }
precondition(consume(makeProbe()) == 42)
precondition(consume(makeGenericProbe([1, 2, 3])) == 3)
precondition(consume(makeGenericProbe("hello")) == 5)
precondition(consume(makeGenericProbe([Int]())) == 0)
print("PASS: opaque conformance")
