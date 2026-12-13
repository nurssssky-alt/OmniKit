import Combine
import SwiftUI

// Keep the last rendered value, even when equality suppressed delivery.
private final class History<Value> {
    var previous: Value?
}

struct TwoValueOnChange<Value: Equatable>: ViewModifier {
    let value: Value
    let initial: Bool
    let action: (Value, Value) -> Void
    @State private var history = History<Value>()

    func body(content: Content) -> some View {
        content.onReceive(Just(value)) { new in
            let previous = history.previous
            history.previous = .some(new)
            if let old = previous {
                if old != new { action(old, new) }
            } else if initial {
                action(new, new)
            }
        }
    }
}
