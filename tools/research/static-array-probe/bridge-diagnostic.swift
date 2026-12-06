import Foundation

func report(_ text: String) {
    FileHandle.standardError.write(Data((text + "\n").utf8))
}
@inline(never) func values() -> [String] { ["alpha", "beta", "gamma"] }
let array = values()
report("swift-count=\(array.count)")
let originalStorage = unsafeBitCast(array, to: AnyObject.self)
report("storage-class=\(NSStringFromClass(type(of: originalStorage)))")
#if COPY
var copy = array
copy.append("temporary")
copy.removeLast()
let copyStorage = unsafeBitCast(copy, to: AnyObject.self)
report("copy-storage-class=\(NSStringFromClass(type(of: copyStorage)))")
let bridged = copy as NSArray
#else
let bridged = array as NSArray
#endif
report("ns-class=\(NSStringFromClass(type(of: bridged)))")
report("ns-count=\(bridged.count)")
#if INDEX
report("ns-element=\(bridged[2])")
#endif
