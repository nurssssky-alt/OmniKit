import Foundation
@inline(never) func values() -> [String] { ["alpha", "beta", "gamma"] }
let array = values()
precondition(array.count == 3 && array[1] == "beta")
#if READ_ONLY
print("PASS: direct array read")
#else
let ns = array as NSArray
precondition(ns.count == 3 && (ns[2] as? String) == "gamma")
print("PASS: static array and Foundation bridge")
#endif
