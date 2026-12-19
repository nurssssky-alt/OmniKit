// Client for the Swift 5.8 AnyObject Array specializations research library.
//
// The runtime checks use ordinary Swift `[AnyObject]` and
// `ContiguousArray<AnyObject>` code paths: append 1000 elements, copy, remove,
// reserveCapacity, read the contents back and confirm copy-on-write.
//
// The twelve `..._Ts5` AnyObject specializations are not emitted by the Swift
// 5.8 compiler with the iOS 16.5 SDK: that stdlib interface declares no
// exported prespecializations (they first appear at iOS 17.0). The
// declarations below name the same symbols with `@_silgen_name`, so the
// client's import table names them and the link binds them to
// `libOmniKitArraySpec58.dylib`. Most of the substitute bodies are also
// called, with values whose layout matches the declared signature.

import Foundation

// A one-word wrapper for the internal `_ArrayBuffer<_>`/`_ContiguousArrayBuffer<_>`
// storage word. It holds an `UnsafeRawPointer`, so the value is trivial and
// not ARC-managed; the two `_consumeAndCreateNew` symbols return an `@owned`
// buffer and consume their input, so they stay referenced but are not called
// from a trivial signature. See `referenceConsumeSymbols`.
struct BufferWord {
    var raw: UnsafeRawPointer
}

@_silgen_name("$sSa034_makeUniqueAndReserveCapacityIfNotB0yyFyXl_Ts5")
func omnikit_make_unique(_ a: inout [AnyObject])
@_silgen_name("$sSa16_createNewBuffer14bufferIsUnique15minimumCapacity13growForAppendySb_SiSbtFyXl_Ts5")
func omnikit_create_buffer(_ a: inout [AnyObject], _ bufferIsUnique: Bool, _ minimumCapacity: Int, _ growForAppend: Bool)
@_silgen_name("$sSa37_appendElementAssumeUniqueAndCapacity_03newB0ySi_xntFyXl_Ts5")
func omnikit_append_element(_ a: inout [AnyObject], _ oldCount: Int, _ newElement: AnyObject)
@_silgen_name("$ss12_ArrayBufferV13_copyContents12initializings16IndexingIteratorVyAByxGG_SitSryxG_tFyXl_Ts5")
func omnikit_copy_contents(_ b: BufferWord, _ p: UnsafeMutableBufferPointer<AnyObject>) -> (BufferWord, Int)
@_silgen_name("$ss12_ArrayBufferV19_getElementSlowPathyyXlSiFyXl_Ts5")
func omnikit_get_element_slow_path(_ b: BufferWord, _ i: Int) -> AnyObject
@_silgen_name("$ss12_ArrayBufferV20_consumeAndCreateNew14bufferIsUnique15minimumCapacity13growForAppendAByxGSb_SiSbtFyXl_Ts5")
func omnikit_array_buffer_consume(_ b: BufferWord, _ bufferIsUnique: Bool, _ minimumCapacity: Int, _ growForAppend: Bool) -> BufferWord
@_silgen_name("$ss15ContiguousArrayV034_makeUniqueAndReserveCapacityIfNotD0yyFyXl_Ts5")
func omnikit_contiguous_make_unique(_ a: inout ContiguousArray<AnyObject>)
@_silgen_name("$ss15ContiguousArrayV12_endMutationyyFyXl_Ts5")
func omnikit_contiguous_end_mutation(_ a: inout ContiguousArray<AnyObject>)
@_silgen_name("$ss15ContiguousArrayV15reserveCapacityyySiFyXl_Ts5")
func omnikit_contiguous_reserve_capacity(_ a: inout ContiguousArray<AnyObject>, _ minimumCapacity: Int)
@_silgen_name("$ss15ContiguousArrayV36_reserveCapacityAssumingUniqueBuffer8oldCountySi_tFyXl_Ts5")
func omnikit_contiguous_reserve_capacity_unique(_ a: inout ContiguousArray<AnyObject>, _ oldCount: Int)
@_silgen_name("$ss15ContiguousArrayV37_appendElementAssumeUniqueAndCapacity_03newD0ySi_xntFyXl_Ts5")
func omnikit_contiguous_append_element(_ a: inout ContiguousArray<AnyObject>, _ oldCount: Int, _ newElement: AnyObject)
@_silgen_name("$ss22_ContiguousArrayBufferV20_consumeAndCreateNew14bufferIsUnique15minimumCapacity13growForAppendAByxGSb_SiSbtFyXl_Ts5")
func omnikit_contiguous_buffer_consume(_ b: BufferWord, _ bufferIsUnique: Bool, _ minimumCapacity: Int, _ growForAppend: Bool) -> BufferWord

// The two `_consumeAndCreateNew` symbols return a buffer the caller owns and
// consume their input, so calling them with a trivial `BufferWord` signature
// would double-release the storage. They stay referenced in the import table
// without being executed: `force` is false at run time but opaque to the
// optimizer.
@inline(never)
func referenceConsumeSymbols(_ force: Bool) {
    guard force else { return }
    let word = BufferWord(raw: UnsafeRawPointer(bitPattern: 0x10)!)
    _ = omnikit_array_buffer_consume(word, false, 0, false)
    _ = omnikit_contiguous_buffer_consume(word, false, 0, false)
}

// MARK: - Ordinary Swift code paths

@inline(never)
func makeArray(_ n: Int) -> [AnyObject] {
    var a: [AnyObject] = ["alpha" as AnyObject, "beta" as AnyObject]
    var i = 0
    while i < n {
        a.append("item-\(i)" as AnyObject)
        i += 1
    }
    return a
}

@inline(never)
func makeContiguous(_ n: Int) -> ContiguousArray<AnyObject> {
    var c = ContiguousArray<AnyObject>()
    c.reserveCapacity(n)
    var i = 0
    while i < n {
        c.append("c-\(i)" as AnyObject)
        i += 1
    }
    return c
}

// MARK: - Substitute-body checks

@inline(never)
func checkArraySpec58Bodies() {
    // makeUniqueAndReserveCapacityIfNotUnique + appendElementAssumeUniqueAndCapacity
    var a: [AnyObject] = ["x" as AnyObject]
    let shared = a
    omnikit_make_unique(&a)
    precondition(shared.count == 1 && a.count == 1, "make_unique preserves copy-on-write")
    omnikit_append_element(&a, 1, "y" as AnyObject)
    precondition(a.count == 2 && (a[1] as? String) == "y", "append_element")
    precondition(shared.count == 1, "append_element preserves copy-on-write")

    // createNewBuffer
    var b: [AnyObject] = ["x" as AnyObject, "y" as AnyObject]
    omnikit_create_buffer(&b, false, 8, true)
    precondition(b.count == 2 && (b[1] as? String) == "y", "createNewBuffer keeps contents")

    // getElementSlowPath
    let c: [AnyObject] = ["x" as AnyObject, "y" as AnyObject, "z" as AnyObject]
    let cWord = unsafeBitCast(c, to: BufferWord.self)
    precondition((omnikit_get_element_slow_path(cWord, 2) as? String) == "z", "getElementSlowPath")

    // _copyContents(initializing:)
    var out = [AnyObject](repeating: "0" as AnyObject, count: 3)
    var copied = -1
    out.withUnsafeMutableBufferPointer { p in
        let (_, count) = omnikit_copy_contents(cWord, p)
        copied = count
    }
    precondition(copied == 3 && (out[0] as? String) == "x" && (out[2] as? String) == "z",
                 "copyContents")
}

@inline(never)
func checkContiguousSpec58Bodies() {
    var c: ContiguousArray<AnyObject> = ["x" as AnyObject]
    let shared = c
    omnikit_contiguous_make_unique(&c)
    precondition(shared.count == 1 && c.count == 1, "contiguous make_unique")
    omnikit_contiguous_reserve_capacity(&c, 16)
    omnikit_contiguous_reserve_capacity_unique(&c, 1)
    omnikit_contiguous_append_element(&c, 1, "y" as AnyObject)
    omnikit_contiguous_end_mutation(&c)
    precondition(c.count == 2 && (c[1] as? String) == "y", "contiguous append chain")
    precondition(shared.count == 1, "contiguous copy-on-write")
}

// MARK: - Ordinary array checks

@inline(never)
func checkArray() {
    var a = makeArray(1000)
    precondition(a.count == 1002, "append 1000: count")
    precondition((a[0] as? String) == "alpha" && (a[1] as? String) == "beta", "first elements")
    precondition((a[1001] as? String) == "item-999", "last element")

    // Copy, then mutate the copy: removing 500 from the copy must leave the
    // original unchanged (copy-on-write).
    let original = a
    a.removeLast(500)
    precondition(a.count == 502, "removeLast")
    precondition(original.count == 1002, "copy-on-write count")
    precondition((original[1001] as? String) == "item-999", "copy-on-write contents")
    precondition((a[501] as? String) == "item-499", "trimmed contents")

    // A copy that shares storage stays independent after another mutation.
    let shared = a
    a.append("extra" as AnyObject)
    precondition(a.count == 503 && shared.count == 502, "shared copy-on-write")
    precondition((a[502] as? String) == "extra", "appended after share")
    precondition((shared[501] as? String) == "item-499", "shared contents")
}

@inline(never)
func checkContiguous() {
    var c = makeContiguous(1000)
    precondition(c.count == 1000, "contiguous append count")
    precondition((c[0] as? String) == "c-0" && (c[999] as? String) == "c-999", "contiguous contents")
    c.reserveCapacity(4096)
    precondition(c.count == 1000 && (c[999] as? String) == "c-999", "reserveCapacity keeps contents")
    let shared = c
    c.removeLast(500)
    precondition(c.count == 500 && shared.count == 1000, "contiguous copy-on-write")
    precondition((shared[999] as? String) == "c-999", "contiguous shared contents")
    precondition((c[499] as? String) == "c-499", "contiguous trimmed contents")
}

// `ProcessInfo` makes the reference condition opaque to the optimizer.
referenceConsumeSymbols(ProcessInfo.processInfo.environment["OMNIKIT_ARRAY_SPEC58_CONSUME"] == "1")
checkArray()
checkContiguous()
checkArraySpec58Bodies()
checkContiguousSpec58Bodies()
print("PASS: Array AnyObject specializations behave")
