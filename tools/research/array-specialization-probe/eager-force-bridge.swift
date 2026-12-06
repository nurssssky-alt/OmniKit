import Foundation
@_silgen_name("omnikit_force_bridge")
public func omnikitForceBridge<T>(_ source: NSArray, _ result: inout [T]?) {
    var values: [T] = []
    values.reserveCapacity(source.count)
    for element in source {
        guard let value = element as? T else { fatalError("array element type mismatch") }
        values.append(value)
    }
    result = values
}
