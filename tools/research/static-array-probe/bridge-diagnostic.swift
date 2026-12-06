import Foundation

func report(_ text: String) {
    FileHandle.standardError.write(Data((text + "\n").utf8))
}
@inline(never) func values() -> [String] { ["alpha", "beta", "gamma"] }
let array = values()
report("swift-count=\(array.count)")
let bridged = array as NSArray
report("ns-count=\(bridged.count)")
#if INDEX
report("ns-element=\(bridged[2])")
#endif
