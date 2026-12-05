import Foundation

let cases: [(String, String)] = [
    ("ascii", "https://example.com/a?x=1"),
    ("space", "https://example.com/a b"),
    ("unicode-path", "https://example.com/путь"),
    ("invalid-percent", "https://example.com/a%zz"),
    ("valid-percent", "https://example.com/a%20b"),
    ("unicode-host", "https://пример.рф/a"),
    ("relative-space", "a b"),
    ("bad-port", "https://example.com:bad/a"),
    ("empty", ""),
    ("host-case", "HTTPS://EXAMPLE.COM/AbC"),
    ("percent-lower", "https://example.com/%c3%a9"),
    ("ipv6", "https://[::1]:443/path#frag"),
    ("bare-percent", "https://example.com/%"),
    ("userinfo", "https://user:pass@example.com/a"),
    ("bracket-path", "https://example.com/[abc]"),
    ("newline", "https://example.com/a\nb"),
    ("host-underscore", "https://my_host.example/a"),
    ("non-ascii-query", "https://example.com/?q=тест")
]
func show(_ value: URLComponents?) -> String {
    guard let value else { return "nil" }
    return value.string ?? "nil-string"
}
func strictCandidate(_ input: String) -> URLComponents? {
    guard let result = URLComponents(string: input), result.string == input else { return nil }
    return result
}
for (name, input) in cases {
    #if os(macOS)
    if #available(macOS 14, *) {
        print("\(name)\tstrict=\(show(URLComponents(string: input, encodingInvalidCharacters: false)))\tencode=\(show(URLComponents(string: input, encodingInvalidCharacters: true)))")
    }
    #else
    print("\(name)\tlegacy=\(show(URLComponents(string: input)))\tcandidateStrict=\(show(strictCandidate(input)))")
    #endif
}
