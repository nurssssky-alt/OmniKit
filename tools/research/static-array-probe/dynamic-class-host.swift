import Foundation
import Darwin
@_silgen_name("make_owned_probe_class") func makeClass() -> UnsafeRawPointer?
@inline(never) func values() -> [String] { ["alpha", "beta", "gamma"] }
#if PROBE_CLASS
guard let cls = makeClass() else { fatalError("class") }
fputs("class-created\n", stderr)
#endif
let array = values()
#if PROBE_CLASS
let object = unsafeBitCast(array, to: UInt.self)
let pageSize = Int(getpagesize())
let page = object & ~UInt(pageSize - 1)
guard mprotect(UnsafeMutableRawPointer(bitPattern: page), pageSize, PROT_READ | PROT_WRITE) == 0 else { fatalError("mprotect") }
fputs("page-writable\n", stderr)
UnsafeMutablePointer<UInt>(bitPattern: object)!.pointee = UInt(bitPattern: cls)
fputs("metadata-replaced\n", stderr)
#endif
precondition(array.count == 3 && array[2] == "gamma")
fputs("direct-ok\n", stderr)
#if MATERIALIZE
let bridged = omnikitBridge(array)
#else
let bridged = array as NSArray
#endif
fputs("converted\n", stderr)
precondition(bridged.count == 3)
fputs("count-ok\n", stderr)
let last = bridged[2]
fputs("element-accessed\n", stderr)
precondition(last as? String == "gamma")
fputs("bridge-ok\n", stderr)
