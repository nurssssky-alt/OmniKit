import SwiftUI

public extension View {
    func probeChange<Value: Equatable>(of value: Value, initial: Bool = false, _ action: @escaping (Value, Value) -> Void) -> some View {
        modifier(TwoValueOnChange(value: value, initial: initial, action: action))
    }
}
