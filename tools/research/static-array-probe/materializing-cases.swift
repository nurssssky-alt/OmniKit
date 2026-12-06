import Foundation

@inline(never) func words() -> [String] { ["alpha", "beta", "gamma"] }
@inline(never) func numbers() -> [Int] { [11, 22, 33] }
let wordsArray = words()
let numbersArray = numbers()
let wordsBridge = wordsArray as NSArray
let numbersBridge = numbersArray as NSArray
precondition(wordsBridge.count == 3 && (wordsBridge[2] as? String) == "gamma")
precondition(numbersBridge.count == 3 && (numbersBridge[2] as? Int) == 33)
let object = NSObject()
#if ARRAY_APPEND
var objects = [NSObject]()
objects.append(object)
#else
let objects = [object]
#endif
let objectBridge = objects as NSArray
precondition(objectBridge.count == 1 && (objectBridge[0] as AnyObject) === object)
let empty: [String] = []
precondition((empty as NSArray).count == 0)
var changed = wordsArray
changed.append("delta")
precondition(wordsBridge.count == 3 && wordsArray.count == 3 && changed.count == 4)
print("PASS: String Int object empty and copy-on-write bridge cases")
