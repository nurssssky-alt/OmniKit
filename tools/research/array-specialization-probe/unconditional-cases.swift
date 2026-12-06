import Foundation
let nilResult = [NSString]._unconditionallyBridgeFromObjectiveC(nil)
let empty = [NSString]._unconditionallyBridgeFromObjectiveC(NSArray())
let valid = [NSString]._unconditionallyBridgeFromObjectiveC(NSArray(objects: "one" as NSString, "two" as NSString))
print("nil=\(nilResult.count) empty=\(empty.count) valid=\(valid.count) element=\(valid[1])")
if ProcessInfo.processInfo.environment["OMNIKIT_OPTIONAL"] == "1" {
    let source = NSArray(object: NSNull())
    let result = [String?]._unconditionallyBridgeFromObjectiveC(source)
    print("optional count=\(result.count) nil=\(result[0] == nil)")
}
if ProcessInfo.processInfo.environment["OMNIKIT_INVALID"] == "1" {
    let bad = [NSString]._unconditionallyBridgeFromObjectiveC(NSArray(object: NSNumber(value: 42)))
    _ = bad[0]
    fatalError("invalid element unexpectedly accepted")
}
