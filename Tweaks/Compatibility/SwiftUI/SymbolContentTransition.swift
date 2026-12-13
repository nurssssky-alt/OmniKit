import SwiftUI
#if !OMNIKIT_DIRECT_TEST
import Symbols
#endif

// For clients explicitly linked with this iOS 16 adapter. Keep the system
// ContentTransition type and its value witnesses for the caller's result.
extension ContentTransition {
    @_silgen_name("$s7SwiftUI17ContentTransitionV12symbolEffect_7optionsACx_7Symbols06SymbolF7OptionsVtAF0cdiF0RzAF0iF0RzlFZ")
    public static func symbolEffect<T: ContentTransitionSymbolEffect & SymbolEffect>(
        _ effect: T,
        options: SymbolEffectOptions = .default
    ) -> Self {
        // SwiftUI 16 cannot express symbol-specific timing or layer options.
        T.self == AutomaticSymbolEffect.self ? .identity : .opacity
    }
}
