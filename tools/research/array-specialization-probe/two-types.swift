import Foundation
let value = NSString(string: "alpha")
let foreign = NSArray(object: value)
let first = foreign as! [NSObject]
let second = foreign as! [NSString]
@inline(never) func readObject(_ a: [NSObject]) -> NSObject { a[0] }
@inline(never) func readString(_ a: [NSString]) -> NSString { a[0] }
precondition(readObject(first) === value)
precondition(readString(second) === value)
print("PASS: both element types")
