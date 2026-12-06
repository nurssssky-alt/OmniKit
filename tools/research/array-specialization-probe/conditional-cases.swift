import Foundation
let good = NSArray(objects: NSString(string:"one"), NSString(string:"two"))
let bad = NSArray(objects: NSString(string:"one"), NSNumber(value:42))
var result: [NSString]? = ["old"]
let ok = [NSString]._conditionallyBridgeFromObjectiveC(good, result: &result)
print("good=\(ok) count=\(result?.count ?? -1)")
result = ["old"]
let failed = [NSString]._conditionallyBridgeFromObjectiveC(bad, result: &result)
print("bad=\(failed) result=\(result == nil ? "nil" : "set")")
