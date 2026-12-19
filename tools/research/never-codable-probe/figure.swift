// `Never: Codable` conformance for the Swift 5.8 / iOS 16 compatibility
// research library.
//
// Swift 5.8's `libswiftCore.dylib` declares `Never` conforming to `Sendable`,
// `Error`, `Equatable`, `Comparable`, `Hashable` and `Identifiable`, but not
// to `Encodable`/`Decodable`. The public SDK interface
// (`Swift.swiftmodule/arm64-apple-ios.swiftinterface`, line 15036) and its
// AST contain no `Never: Encodable` or `Never: Decodable` conformance, so
// Swift source that treats `Never` as `Codable` cannot type-check against the
// system stdlib alone.
//
// This file is compiled as a primary file of the `Swift` module, the same way
// `array-specialization-58/specializations.swift` is, so the compiler emits
// the witness tables and conformance descriptors under `Swift`'s own mangled
// names (`$ss5NeverOSEsWP`, `$ss5NeverOSesWP`, ...) instead of a module-local
// copy.

extension Never: Encodable {
    public func encode(to encoder: Encoder) throws {}
}

extension Never: Decodable {
    public init(from decoder: Decoder) throws {
        throw DecodingError.dataCorrupted(
            .init(codingPath: [], debugDescription: "Never cannot be decoded"))
    }
}
