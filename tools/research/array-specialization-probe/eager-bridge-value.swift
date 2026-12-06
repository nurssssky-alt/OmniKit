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

func eagerBridgeValue<T>(_ element: Any, as type: T.Type) -> T? {
    if let value = element as? T {
        return .some(value)
    }
    if element is NSNull, let optionalType = T.self as? OptionalValue.Type,
       let nilValue = optionalType.nilValue as? T {
        return .some(nilValue)
    }
    return .none
}
