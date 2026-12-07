import Foundation
let cases = [
 "", "https://example.com", "HTTPS://EXAMPLE.COM/AbC", "https://example.com/a;b", "https://:/~~+",
 "https://пример.рф/a", "https://bücher.example/a", "https://faß.de", "https://例え.テスト/a", "https://mañana.example",
 "https://a\u{0301}.example/", "https://xn--bcher-kva.example", "https://😀.example/", "https://[::1]:443/a",
 "https://[fe80::1%25en0]/", "https://[fe80::1%en0]/", "https://[::1", "https://[abc]/", "https://foo:bad/a", "https://foo:/a",
 "https://user:pass@example.com/a", "https://user@@example.com/a", "https://user name@example.com/a", "https://a_b.example/",
 "https://foo..example/", "https://-foo.example/", "https://foo-.example/", "https://.example/", "https://example./",
 "a b", "a%zz", "a%", "a%20b", "a%2fb", "a;b", "a[b]", "a\nb", "a\0b", "?a=b&x=é", "#fragment [a]",
 "https://example.com/" + String(repeating: "a", count: 3000),
 "https://" + String(repeating: "a", count: 2100) + ".example/",
 "http://e.com/?x=1#frag", "//example.com/p", "mailto:a@example.com", "data:text/plain,abc", "a:b:c", ":relative"
]
func repr(_ value: String?) -> String { value.map { Data($0.utf8).base64EncodedString() } ?? "-" }
for (i,input) in cases.enumerated() {
 #if os(macOS)
 let strict = URLComponents(string: input, encodingInvalidCharacters: false)?.string
 let encoded = URLComponents(string: input, encodingInvalidCharacters: true)?.string
 #else
 let strict = RFC3986Parser.parse(urlString: input, encodingInvalidCharacters: false)?.urlString
 let encoded = RFC3986Parser.parse(urlString: input, encodingInvalidCharacters: true)?.urlString
 #endif
 print("\(i)\t\(repr(input))\t\(repr(strict))\t\(repr(encoded))")
}
