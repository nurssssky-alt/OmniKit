import SwiftUI
import Symbols

// With the iOS 18 SDK this call is bound to the SwiftUI framework.
@inline(never)
func transition<T: ContentTransitionSymbolEffect & SymbolEffect>(
    _ effect: T, options: SymbolEffectOptions
) -> ContentTransition {
    .symbolEffect(effect, options: options)
}

print("entered transition client")
let automatic = transition(AutomaticSymbolEffect.automatic, options: .default)
let replace = transition(ReplaceSymbolEffect.upUp.wholeSymbol, options: .speed(1.5))
let magic = transition(ReplaceSymbolEffect.replace.magic(fallback: .downUp), options: .default)
precondition(automatic == .identity)
precondition(replace == .opacity && magic == .opacity)
precondition(ContentTransition.identity != .opacity)
print("PASS: native SwiftUI identity and opacity for automatic, replace and magic")
