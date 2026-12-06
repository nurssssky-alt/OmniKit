import Foundation
let nilResult = [NSString]._unconditionallyBridgeFromObjectiveC(nil)
let empty = [NSString]._unconditionallyBridgeFromObjectiveC(NSArray())
let valid = [NSString]._unconditionallyBridgeFromObjectiveC(NSArray(objects: "one" as NSString, "two" as NSString))
print("nil=\(nilResult.count) empty=\(empty.count) valid=\(valid.count) element=\(valid[1])")
if ProcessInfo.processInfo.environment["OMNIKIT_OPTIONAL"] == "1" {
    let source = NSArray(object: NSNull())
    let result = [String?]._unconditionallyBridgeFromObjectiveC(source)
    print("optional count=\(result.count) nil=\(result[0] == nil)")
    let nested = [String??]._unconditionallyBridgeFromObjectiveC(source)
    let shape: String
    switch nested[0] { case .none: shape = "outer-nil"; case .some(.none): shape = "inner-nil"; case .some(.some): shape = "value" }
    print("nested shape=\(shape)")
    let nullableNull = [NSNull?]._unconditionallyBridgeFromObjectiveC(source)
    print("nullableNull isNil=\(nullableNull[0] == nil)")
    let any = [Any]._unconditionallyBridgeFromObjectiveC(source)
    print("any isNSNull=\(any[0] is NSNull)")
    let mutable = NSMutableArray(object: NSString(string: "before"))
    let snapshot = [NSString]._unconditionallyBridgeFromObjectiveC(mutable)
    mutable[0] = NSString(string: "after")
    print("mutableSnapshot=\(snapshot[0])")
}
if ProcessInfo.processInfo.environment["OMNIKIT_INVALID"] == "1" {
    let bad = [NSString]._unconditionallyBridgeFromObjectiveC(NSArray(object: NSNumber(value: 42)))
    _ = bad[0]
    fatalError("invalid element unexpectedly accepted")
}
