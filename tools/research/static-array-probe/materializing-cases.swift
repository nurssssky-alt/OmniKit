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
#if ARRAY_APPEND
@inline(never) func ownershipCheck() {
    weak var weakObject: NSObject?
    autoreleasepool {
        var held = [NSObject]()
        autoreleasepool {
            let item = NSObject()
            weakObject = item
            held.append(item)
        }
        precondition(weakObject != nil)
        held.removeAll()
    }
    precondition(weakObject == nil)
}
ownershipCheck()
@inline(never) func bridgedOwnershipCheck() {
    weak var weakObject: NSObject?
    autoreleasepool {
        let item = NSObject()
        weakObject = item
        let foreign = NSArray(object: item)
        let converted = foreign as! [NSObject]
        for _ in 0..<8 { precondition(converted[0] === item) }
        precondition(weakObject != nil)
    }
    precondition(weakObject == nil)
}
bridgedOwnershipCheck()
let secondObject = NSObject()
let thirdObject = NSObject()
let foreign = NSArray(objects: object, secondObject, thirdObject)
let converted = foreign as! [NSObject]
precondition(converted.count == 3)
for _ in 0..<8 {
    precondition(converted[0] === object)
    precondition(converted[1] === secondObject)
    precondition(converted[2] === thirdObject)
}
if ProcessInfo.processInfo.environment["OMNIKIT_TEST_BOUNDS"] == "1" {
    _ = converted[3]
    fatalError("out-of-bounds access unexpectedly returned")
}
if ProcessInfo.processInfo.environment["OMNIKIT_TEST_TYPE"] == "1" {
    let mixed = NSArray(object: NSNumber(value: 42))
    let invalid = mixed as! [NSString]
    _ = invalid[0]
    fatalError("invalid element unexpectedly accepted")
}
let sharedObjects = objects
for _ in 0..<128 { objects.append(NSObject()) }
precondition(sharedObjects.count == 1)
precondition(objects.count == 129)
objects.removeLast(128)
#endif
let objectBridge = objects as NSArray
precondition(objectBridge.count == 1 && (objectBridge[0] as AnyObject) === object)
let empty: [String] = []
precondition((empty as NSArray).count == 0)
var changed = wordsArray
changed.append("delta")
precondition(wordsBridge.count == 3 && wordsArray.count == 3 && changed.count == 4)
print("PASS: String Int object empty and copy-on-write bridge cases")
