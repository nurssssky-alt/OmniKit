import Foundation

@_silgen_name("omniKitUsesStaticStorage")
private func usesStaticStorage<Element>(_ value: [Element]) -> Bool

// Dispatch through Foundation's conformance. Specializing this helper to
// Array could call the very entry point this library provides recursively.
@inline(never)
@_optimize(none)
private func foundationBridge<Value: _ObjectiveCBridgeable>(_ value: Value) -> Value._ObjectiveCType {
    value._bridgeToObjectiveC()
}

extension Array {
    @_silgen_name("$sSa10FoundationE19_bridgeToObjectiveCSo7NSArrayCyF")
    public func materializedBridge() -> NSArray {
        guard usesStaticStorage(self) else { return foundationBridge(self) }

        // Array(self) can share the original untyped storage. Copy from a
        // typed buffer so Foundation can defer boxing with Element intact.
        let copy = withUnsafeBufferPointer { Array($0) }
        precondition(!usesStaticStorage(copy))
        return foundationBridge(copy)
    }
}
