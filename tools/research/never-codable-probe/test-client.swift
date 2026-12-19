// Client for the Swift 5.8 `Never: Codable` research library.
//
// Swift 5.8's `libswiftCore.dylib` declares `Never` with `Sendable`, `Error`,
// `Equatable`, `Comparable`, `Hashable` and `Identifiable` only; the public
// SDK interface (`Swift.swiftmodule/arm64-apple-ios.swiftinterface`) has no
// `Never: Encodable`/`Never: Decodable` conformance. Generic Swift source
// that requires `Never` to be `Codable` therefore needs the two witness
// tables `$ss5NeverOSEsWP`/`$ss5NeverOSesWP` that the system stdlib does not
// provide.
//
// `test-device.sh` compiles this client against a private copy of the SDK
// interface with those two conformances added (never the SDK itself), links
// the client with `libOmniKitNeverCodable.dylib` as a positional input before
// an augmented `libswiftCore.tbd`, and signs both images. The client's
// generated code then imports the witness tables from `libswiftCore`, and the
// link binds those imports to `libOmniKitNeverCodable.dylib`.
//
// The checks below exercise the conformance the way application code would:
// `Payload` stores a `Never?`, which goes through the conditional
// `Optional: Codable where Wrapped: Codable` witness, and `roundTrip`,
// `encodeThru` and `decodeThru` are the generic entry points that need
// `Never` to satisfy the `Encodable`/`Decodable` requirements.

import Foundation

// The synthesized Codable requires `Never` to conform to both protocols.
struct Payload: Codable {
    var never: Never?
}

// Round trip through the `Codable` requirement: decode `{"never":null}` and
// encode the value back. This is the generic path an app would call.
func roundTrip<T: Codable>(_ type: T.Type) -> String {
    let decoder = JSONDecoder()
    let encoder = JSONEncoder()
    let value = try! decoder.decode(type, from: Data("{\"never\":null}".utf8))
    return String(decoding: try! encoder.encode(value), as: UTF8.self)
}

// Generic encode through the `Encodable` requirement.
func encodeThru<T: Encodable>(_ value: T) -> String {
    return String(decoding: try! JSONEncoder().encode(value), as: UTF8.self)
}

// Generic decode through the `Decodable` requirement.
func decodeThru<T: Decodable>(_ type: T.Type, _ json: String) -> T? {
    return try? JSONDecoder().decode(type, from: Data(json.utf8))
}

// Name `Never` itself as the generic argument. `Never` has no values, so the
// body cannot run; the generic requirements record the two witness tables as
// undefined imports, which the link binds to `libOmniKitNeverCodable`.
@inline(never)
func neverEncodableRequirement(_ reachable: Bool) -> String {
    guard reachable else { return "" }
    let value: Never = fatalError()
    return encodeThru(value)
}

@inline(never)
func neverDecodableRequirement(_ reachable: Bool) -> Never? {
    guard reachable else { return nil }
    return decodeThru(Never.self, "null")
}

@inline(never)
func neverRoundTrip(_ reachable: Bool) -> String {
    guard reachable else { return "" }
    return roundTrip(Never.self)
}

// MARK: - Runtime checks

let decoded = decodeThru(Payload.self, "{\"never\":null}")
precondition(decoded != nil, "Payload decodes from {\"never\":null}")
precondition(decoded!.never == nil, "Payload.never stays nil for a null field")

let encoded = encodeThru(Payload(never: nil))
precondition(encoded == "{}", "Payload encodes to an empty object")

let roundTripped = roundTrip(Payload.self)
precondition(roundTripped == "{}", "roundTrip re-encodes to an empty object")

// The direct `Never` generic paths are referenced without executing them:
// `Never` has no values, so there is nothing to pass to the encoder/decoder.
// `Environment` keeps the branch false and opaque to the optimizer.
let direct = ProcessInfo.processInfo.environment["OMNIKIT_NEVER_CODABLE_DIRECT"] == "1"
if direct {
    print(neverEncodableRequirement(true))
    print(neverDecodableRequirement(true) as Any)
    print(neverRoundTrip(true))
}

print("PASS: Never Codable witnesses behave")
