import Foundation

#if !os(macOS)
func makeComponents(_ parsed: URLParseInfo) -> URLComponents? {
    guard let result = OmniComponents(parsed.scheme.map(String.init), parsed.user.map(String.init), parsed.password.map(String.init), parsed.host.map(String.init), parsed.port.map(NSNumber.init(value:)), String(parsed.path), parsed.query.map(String.init), parsed.fragment.map(String.init)) else { return nil }
    return result as URLComponents
}
#endif
let alphabet = Array("abcXYZ012:/?#[]@!$&'()*+,;=%.-_~ éй")
var state: UInt64 = 0x7d4a9b31
func next() -> UInt64 { state = state &* 6364136223846793005 &+ 1442695040888963407; return state }
func repr(_ value: String?) -> String {
    guard let value else { return "-" }
    return Data(value.utf8).base64EncodedString()
}
for i in 0..<2000 {
    let prefix = i % 4 == 0 ? "https://example.com/" : i % 4 == 1 ? "https://" : i % 4 == 2 ? "path/" : ""
    let count = Int(next() % 30)
    var input = prefix
    for _ in 0..<count { input.append(alphabet[Int(next() % UInt64(alphabet.count))]) }
    #if os(macOS)
    if #available(macOS 14, *) {
        let strict = URLComponents(string: input, encodingInvalidCharacters: false)?.string
        let encoded = URLComponents(string: input, encodingInvalidCharacters: true)?.string
        print("\(i)\t\(repr(input))\t\(repr(strict))\t\(repr(encoded))")
    }
    #else
    let strict = RFC3986Parser.parse(urlString: input, encodingInvalidCharacters: false).flatMap(makeComponents)?.string
    let encoded = RFC3986Parser.parse(urlString: input, encodingInvalidCharacters: true).flatMap(makeComponents)?.string
    print("\(i)\t\(repr(input))\t\(repr(strict))\t\(repr(encoded))")
    #endif
}
