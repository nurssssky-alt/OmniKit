import Foundation
import Darwin
#if INTEGER
@inline(never) func values() -> [Int] { [11, 22, 33] }
#else
@inline(never) func values() -> [String] { ["alpha", "beta", "gamma"] }
#endif
let array = values()
var copy = array
#if INTEGER
copy.append(44)
#else
copy.append("temporary")
#endif
copy.removeLast()
let source = unsafeBitCast(copy, to: UInt.self)
let target = unsafeBitCast(array, to: UInt.self)
let targetPointer = UnsafeMutablePointer<UInt>(bitPattern: target)!
let sourcePointer = UnsafePointer<UInt>(bitPattern: source)!
let pageSize = Int(getpagesize())
let page = target & ~UInt(pageSize - 1)
guard mprotect(UnsafeMutableRawPointer(bitPattern: page), pageSize, PROT_READ | PROT_WRITE) == 0 else { fatalError("mprotect") }
targetPointer.pointee = sourcePointer.pointee
let bridged = array as NSArray
#if INTEGER
precondition(bridged.count == 3 && (bridged[2] as? Int) == 33)
#else
precondition(bridged.count == 3 && (bridged[2] as? String) == "gamma")
#endif
precondition(array.count == 3 && copy == array)
print("PASS: concrete storage metadata bridge")
