import Foundation
@_silgen_name("omnikit_unconditional_bridge")
public func bridgeUnconditional<T>(_ source: NSArray?) -> [T] {
    guard let source else { return [] }
    var values: [T] = []
    values.reserveCapacity(source.count)
    for element in source {
        guard let value = element as? T else { fatalError("array element type mismatch") }
        values.append(value)
    }
    return values
}
