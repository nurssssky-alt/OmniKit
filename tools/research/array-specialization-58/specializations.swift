// Swift 5.8, arm64, iOS 16 only.
//
// Literal AnyObject-specialized bodies of the libswiftCore Array entry points
// listed under family `SwiftCore.Array` in docs/research/claude-requirements.json.
// Each body is the Swift 5.8 standard library implementation copied from the SDK
// `arm64-apple-ios.swiftinterface`, with the stdlib internals it calls named
// directly. Swift 5.8 emits these specializations through `@_specialize`, which
// gives them the `..._Ts5` suffix; here the same mangling is written by hand with
// `@_silgen_name`, so the linker exports the symbols libswiftCore itself no longer
// contains.
//
// Upstream copyright: Apple Inc. and the Swift project authors, Apache 2.0 with
// Runtime Library Exception. See ../../../Tweaks/Compatibility/SwiftCore/README.md.

// MARK: - Array (specialized for Element == AnyObject)

@_silgen_name("$sSa034_makeUniqueAndReserveCapacityIfNotB0yyFyXl_Ts5")
internal func _makeUniqueAndReserveCapacityIfNotUniqueAnyObject(_ a: inout [AnyObject]) {
    if _slowPath(!a._buffer.beginCOWMutation()) {
        a._buffer = a._buffer._consumeAndCreateNew(bufferIsUnique: false,
                                                   minimumCapacity: a.count &+ 1,
                                                   growForAppend: true)
    }
}

@_silgen_name("$sSa16_createNewBuffer14bufferIsUnique15minimumCapacity13growForAppendySb_SiSbtFyXl_Ts5")
internal func _createNewBufferAnyObject(_ a: inout [AnyObject],
                                        bufferIsUnique: Bool,
                                        minimumCapacity: Int,
                                        growForAppend: Bool) {
    _internalInvariant(!bufferIsUnique || a._buffer.isUniquelyReferenced())
    a._buffer = a._buffer._consumeAndCreateNew(bufferIsUnique: bufferIsUnique,
                                               minimumCapacity: minimumCapacity,
                                               growForAppend: growForAppend)
}

@_silgen_name("$sSa37_appendElementAssumeUniqueAndCapacity_03newB0ySi_xntFyXl_Ts5")
internal func _appendElementAssumeUniqueAndCapacityAnyObject(_ a: inout [AnyObject],
                                                              _ oldCount: Int,
                                                              newElement: __owned AnyObject) {
    _internalInvariant(a._buffer.isMutableAndUniquelyReferenced())
    _internalInvariant(a._buffer.mutableCapacity >= a._buffer.mutableCount &+ 1)

    a._buffer.mutableCount = oldCount &+ 1
    (a._buffer.mutableFirstElementAddress + oldCount).initialize(to: newElement)
}

// MARK: - _ArrayBuffer (specialized for Element == AnyObject)

@_silgen_name("$ss12_ArrayBufferV13_copyContents12initializings16IndexingIteratorVyAByxGG_SitSryxG_tFyXl_Ts5")
internal func _copyContentsAnyObject(_ b: _ArrayBuffer<AnyObject>,
                                     initializing buffer: UnsafeMutableBufferPointer<AnyObject>) -> (IndexingIterator<_ArrayBuffer<AnyObject>>, UnsafeMutableBufferPointer<AnyObject>.Index) {
    if _fastPath(b._isNative) {
        let (_, c) = b._native._copyContents(initializing: buffer)
        return (IndexingIterator(_elements: b, _position: c), c)
    }
    guard buffer.count > 0 else { return (b.makeIterator(), 0) }
    let ptr = UnsafeMutableRawPointer(buffer.baseAddress)?
        .assumingMemoryBound(to: AnyObject.self)
    let (_, c) = b._nonNative._copyContents(
        initializing: UnsafeMutableBufferPointer(start: ptr, count: buffer.count))
    return (IndexingIterator(_elements: b, _position: c), c)
}

@_silgen_name("$ss12_ArrayBufferV19_getElementSlowPathyyXlSiFyXl_Ts5")
internal func _getElementSlowPathAnyObject(_ b: _ArrayBuffer<AnyObject>, _ i: Int) -> AnyObject {
    return b._getElementSlowPath(i)
}

@_silgen_name("$ss12_ArrayBufferV20_consumeAndCreateNew14bufferIsUnique15minimumCapacity13growForAppendAByxGSb_SiSbtFyXl_Ts5")
internal func _consumeAndCreateNewAnyObjectArrayBuffer(_ b: __owned _ArrayBuffer<AnyObject>,
                                                       bufferIsUnique: Bool,
                                                       minimumCapacity: Int,
                                                       growForAppend: Bool) -> _ArrayBuffer<AnyObject> {
    return b._consumeAndCreateNew(bufferIsUnique: bufferIsUnique,
                                  minimumCapacity: minimumCapacity,
                                  growForAppend: growForAppend)
}

// MARK: - ContiguousArray (specialized for Element == AnyObject)

@_silgen_name("$ss15ContiguousArrayV034_makeUniqueAndReserveCapacityIfNotD0yyFyXl_Ts5")
internal func _makeUniqueAndReserveCapacityIfNotUniqueAnyObject(_ a: inout ContiguousArray<AnyObject>) {
    if _slowPath(!a._buffer.beginCOWMutation()) {
        _createNewBufferAnyObjectContiguous(&a,
                                            bufferIsUnique: false,
                                            minimumCapacity: a.count &+ 1,
                                            growForAppend: true)
    }
}

@_silgen_name("$ss15ContiguousArrayV12_endMutationyyFyXl_Ts5")
internal func _endMutationAnyObject(_ a: inout ContiguousArray<AnyObject>) {
    a._buffer.endCOWMutation()
}

@_silgen_name("$ss15ContiguousArrayV15reserveCapacityyySiFyXl_Ts5")
internal func reserveCapacityAnyObject(_ a: inout ContiguousArray<AnyObject>, _ minimumCapacity: Int) {
    _reserveCapacityImplAnyObject(&a, minimumCapacity: minimumCapacity, growForAppend: false)
    _endMutationAnyObject(&a)
}

@_silgen_name("$ss15ContiguousArrayV36_reserveCapacityAssumingUniqueBuffer8oldCountySi_tFyXl_Ts5")
internal func _reserveCapacityAssumingUniqueBufferAnyObject(_ a: inout ContiguousArray<AnyObject>,
                                                              oldCount: Int) {
    // Due to make_mutable hoisting the situation can arise where we hoist
    // _makeMutableAndUnique out of loop and use it to replace
    // _makeUniqueAndReserveCapacityIfNotUnique that precedes this call. If the
    // array was empty _makeMutableAndUnique does not replace the empty array
    // buffer by a unique buffer (it just replaces it by the empty array
    // singleton).
    // This specific case is okay because we will make the buffer unique in this
    // function because we request a capacity > 0 and therefore _copyToNewBuffer
    // will be called creating a new buffer.
    let capacity = a._buffer.mutableCapacity
    _internalInvariant(capacity == 0 || a._buffer.isMutableAndUniquelyReferenced())

    if _slowPath(oldCount &+ 1 > capacity) {
        _createNewBufferAnyObjectContiguous(&a,
                                            bufferIsUnique: capacity > 0,
                                            minimumCapacity: oldCount &+ 1,
                                            growForAppend: true)
    }
}

@_silgen_name("$ss15ContiguousArrayV37_appendElementAssumeUniqueAndCapacity_03newD0ySi_xntFyXl_Ts5")
internal func _appendElementAssumeUniqueAndCapacityAnyObject(_ a: inout ContiguousArray<AnyObject>,
                                                              _ oldCount: Int,
                                                              newElement: __owned AnyObject) {
    _internalInvariant(a._buffer.isMutableAndUniquelyReferenced())
    _internalInvariant(a._buffer.mutableCapacity >= a._buffer.mutableCount &+ 1)

    a._buffer.mutableCount = oldCount &+ 1
    (a._buffer.mutableFirstElementAddress + oldCount).initialize(to: newElement)
}

@inline(never)
internal func _createNewBufferAnyObjectContiguous(_ a: inout ContiguousArray<AnyObject>,
                                                  bufferIsUnique: Bool,
                                                  minimumCapacity: Int,
                                                  growForAppend: Bool) {
    _internalInvariant(!bufferIsUnique || a._buffer.isUniquelyReferenced())
    a._buffer = a._buffer._consumeAndCreateNew(bufferIsUnique: bufferIsUnique,
                                               minimumCapacity: minimumCapacity,
                                               growForAppend: growForAppend)
}

internal func _reserveCapacityImplAnyObject(_ a: inout ContiguousArray<AnyObject>,
                                            minimumCapacity: Int,
                                            growForAppend: Bool) {
    let isUnique = a._buffer.beginCOWMutation()
    if _slowPath(!isUnique || a._buffer.mutableCapacity < minimumCapacity) {
        _createNewBufferAnyObjectContiguous(&a,
                                            bufferIsUnique: isUnique,
                                            minimumCapacity: Swift.max(minimumCapacity, a._buffer.count),
                                            growForAppend: growForAppend)
    }
    _internalInvariant(a._buffer.mutableCapacity >= minimumCapacity)
    _internalInvariant(a._buffer.mutableCapacity == 0 ||
                       a._buffer.isUniquelyReferenced())
}

// MARK: - _ContiguousArrayBuffer (specialized for Element == AnyObject)

@_silgen_name("$ss22_ContiguousArrayBufferV20_consumeAndCreateNew14bufferIsUnique15minimumCapacity13growForAppendAByxGSb_SiSbtFyXl_Ts5")
internal func _consumeAndCreateNewAnyObjectContiguousArrayBuffer(_ b: __owned _ContiguousArrayBuffer<AnyObject>,
                                                                 bufferIsUnique: Bool,
                                                                 minimumCapacity: Int,
                                                                 growForAppend: Bool) -> _ContiguousArrayBuffer<AnyObject> {
    return b._consumeAndCreateNew(bufferIsUnique: bufferIsUnique,
                                  minimumCapacity: minimumCapacity,
                                  growForAppend: growForAppend)
}
