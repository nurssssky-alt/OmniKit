import Foundation
@_silgen_name("omnikit_unconditional_bridge")
public func bridgeUnconditional<T>(_ source: NSArray?) -> [T] {
    guard let source else { return [] }
    var values: [T] = []
    values.reserveCapacity(source.count)
    for element in source {
        guard let value = eagerBridgeValue(element, as: T.self) else { fatalError("array element type mismatch") }
        values.append(value)
    }
    return values
}
