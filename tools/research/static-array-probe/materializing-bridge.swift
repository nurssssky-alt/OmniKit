import Foundation
@_silgen_name("omnikit_bridge")
public func omnikitBridge<T>(_ array: [T]) -> NSArray {
    var result: [T] = []
    result.reserveCapacity(array.count)
    for element in array { result.append(element) }
    return result as NSArray
}
