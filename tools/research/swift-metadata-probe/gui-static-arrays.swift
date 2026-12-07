import Foundation
@inline(never) func fixtureWords() -> [String] { ["alpha", "beta", "gamma"] }
@inline(never) func fixtureNumbers() -> [Int] { [11, 22, 33] }
@_cdecl("omnikit_static_test")
public func omnikitStaticTest() -> Int32 {
    let words = fixtureWords()
    let numbers = fixtureNumbers()
    let bridgedWords = words as NSArray
    let bridgedNumbers = numbers as NSArray
    guard bridgedWords.count == 3, bridgedWords[2] as? String == "gamma",
          bridgedNumbers.count == 3, bridgedNumbers[2] as? Int == 33 else { return 0 }
    return 1
}
