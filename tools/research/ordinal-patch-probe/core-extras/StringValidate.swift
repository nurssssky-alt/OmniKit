// Swift 5.8, arm64, iOS 16+.
//
// Implementation of `static Swift.String._validate<A: Swift._UnicodeEncoding>(
// _: Swift.UnsafeBufferPointer<A.CodeUnit>, as: A.Type) -> Swift.String?`,
// a Swift 6 standard library addition that the iOS 16.7 `libswiftCore.dylib`
// does not export. Claude binds this symbol to the `libCore` carrier of
// `libswiftCore.dylib`; a zero-data stub there raises SIGILL as soon as the
// process runs the function, so the carrier needs a real body.
//
// The Swift 5.8 standard library already has the generic decoder this function
// is a validating wrapper around: `String._fromCodeUnits(_:encoding:repair:)`
// takes any `Collection` of `Encoding.CodeUnit` and, with `repair: false`,
// returns `nil` when the code units are not valid `Encoding`. That is the
// entire contract of Swift 6's `_validate`: return a `String` for valid code
// units of `A`, `nil` otherwise. Delegating keeps the behaviour identical to
// the stdlib's own decoding for UTF8, UTF16 and UTF32 (and any other
// `_UnicodeEncoding`), including surrogate pair and scalar-range rules.
//
// Upstream copyright: Apple Inc. and the Swift project authors, Apache 2.0
// with Runtime Library Exception.

extension String {
    @inline(never)
    @_silgen_name("$sSS9_validate_2asSSSgSRy8CodeUnitQzG_xmts16_UnicodeEncodingRzlFZ")
    internal static func _validate<A: _UnicodeEncoding>(
        _ buffer: UnsafeBufferPointer<A.CodeUnit>, as: A.Type
    ) -> String? {
        return String._fromCodeUnits(buffer, encoding: A.self, repair: false)?.0
    }
}
