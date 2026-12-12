// Swift 5.8, arm64, iOS 16 only. The compiler emits the object header and
// tail-allocated elements. No generic Element metadata lives in the class.
// Based on swift-6.2-RELEASE, stdlib/public/core/ContiguousArrayBuffer.swift.
// Copyright Apple Inc. and the Swift project authors, Apache 2.0 with Runtime
// Library Exception. See ../Observation/LICENSE.txt.

@_fixed_layout
@usableFromInline
@_objc_non_lazy_realization
internal final class __StaticArrayStorage: __ContiguousArrayStorageBase {
    @nonobjc
    internal init(_doNotCallMe: ()) {
        fatalError("Only the compiler can create static array storage")
    }

    override internal func canStoreElements(ofDynamicType _: Any.Type) -> Bool {
        false
    }

    override internal var staticElementType: Any.Type {
        fatalError("Static array storage has no runtime element type")
    }
}

// This file builds as one primary file of Swift. Use its own storage
// classification, including the native/foreign check before unwrapping.
@_silgen_name("omniKitUsesStaticStorage")
public func usesStaticStorage<Element>(_ value: [Element]) -> Bool {
    value._buffer._isNative && value._buffer._native._storage is __StaticArrayStorage
}
