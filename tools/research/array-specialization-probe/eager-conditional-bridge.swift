import Foundation

private protocol OptionalValue {
    static var nilValue: Any { get }
}

extension Optional: OptionalValue {
    fileprivate static var nilValue: Any {
        if let innerType = Wrapped.self as? OptionalValue.Type,
           let innerNil = innerType.nilValue as? Wrapped {
            return Self.some(innerNil) as Any
        }
        return Self.none as Any
    }
}
@_silgen_name("omnikit_conditional_bridge")
public func bridgeConditional<T>(_ source: NSArray, _ result: inout [T]?) -> Bool {
    var values: [T] = []
    values.reserveCapacity(source.count)
    for element in source {
        if let value = element as? T {
            values.append(value)
        } else if element is NSNull, let optionalType = T.self as? OptionalValue.Type,
                  let nilValue = optionalType.nilValue as? T {
            values.append(nilValue)
        } else {
            result = nil
            return false
        }
    }
    result = values
    return true
}
