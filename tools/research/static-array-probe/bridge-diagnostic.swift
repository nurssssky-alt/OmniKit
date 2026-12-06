import Foundation

func report(_ text: String) {
    FileHandle.standardError.write(Data((text + "\n").utf8))
}
@inline(never) func values() -> [String] { ["alpha", "beta", "gamma"] }
let array = values()
report("swift-count=\(array.count)")
#if COPY
var copy = array
copy.append("temporary")
copy.removeLast()
let bridged = copy as NSArray
#else
let bridged = array as NSArray
#endif
report("ns-class=\(NSStringFromClass(type(of: bridged)))")
report("ns-count=\(bridged.count)")
#if INDEX
report("ns-element=\(bridged[2])")
#endif
