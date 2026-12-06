import Foundation
let object = NSObject()
var value: [AnyObject] = [object]
let shared = value
value.omnikitMakeUnique()
value.append(NSObject())
precondition(shared.count == 1 && shared[0] === object)
precondition(value.count == 2 && value[0] === object)
var empty: [AnyObject] = []
empty.omnikitMakeUnique()
empty.append(object)
precondition(empty.count == 1 && empty[0] === object)
print("PASS: AnyObject reserve wrapper preserves copy and append")
