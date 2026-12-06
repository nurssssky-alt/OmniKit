import Foundation
import Darwin
@inline(never) func values() -> [String] { ["alpha", "beta", "gamma"] }
let array = values()
var copy = array
copy.append("temporary")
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
precondition(bridged.count == 3 && (bridged[2] as? String) == "gamma")
print("PASS: string storage metadata bridge")
