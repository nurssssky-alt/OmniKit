import Foundation
@_silgen_name("omnikit_conditional_bridge")
public func bridgeConditional<T>(_ source: NSArray, _ result: inout [T]?) -> Bool {
    var values: [T] = []
    values.reserveCapacity(source.count)
    for element in source {
        guard let value = eagerBridgeValue(element, as: T.self) else {
            result = nil
            return false
        }
        values.append(value)
    }
    result = values
    return true
}
