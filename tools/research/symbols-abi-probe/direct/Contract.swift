// Owned direct ABI check for explicitly linked iPad test apps only.
//
// Compiled into the OmniKit module alongside Symbols.swift and
// SymbolContentTransition.swift. Both of those sources are re-exported from
// the same module, so this file must not import Symbols.
//
// OmniKitDirectCheck() returns 0 only when every check below holds. Each
// distinct failure returns its own nonzero error code; no traps are used.

import Foundation
import SwiftUI

@inline(never)
private func checkVariableColor() -> Int32 {
    let base = VariableColorSymbolEffect.variableColor
    let iterations = [base, base.iterative, base.cumulative]
    var values: [VariableColorSymbolEffect] = []
    values.reserveCapacity(27)
    for iteration in iterations {
        for direction in [iteration, iteration.reversing, iteration.nonReversing] {
            values.append(direction)
            values.append(direction.hideInactiveLayers)
            values.append(direction.dimInactiveLayers)
        }
    }
    guard values.count == 27 else { return 1 }
    guard Set(values).count == 27 else { return 2 }

    var configurations: Set<SymbolEffectConfiguration> = []
    for value in values {
        configurations.insert(value.configuration)
    }
    guard configurations.count == 27 else { return 3 }

    guard base.iterative.iterative == base.iterative else { return 4 }
    guard base.iterative.cumulative == base.cumulative else { return 5 }
    guard base.cumulative.iterative == base.iterative else { return 6 }
    guard base.reversing.nonReversing == base.nonReversing else { return 7 }
    guard base.hideInactiveLayers.dimInactiveLayers == base.dimInactiveLayers else { return 8 }
    guard base.iterative.reversing.dimInactiveLayers
        == base.dimInactiveLayers.reversing.iterative else { return 9 }

    for left in values {
        for right in values {
            let equal = left == right
            guard equal == (left.configuration == right.configuration) else { return 10 }
            guard equal == (left.hashValue == right.hashValue) || !equal else { return 11 }
        }
    }
    return 0
}

@inline(never)
private func transition<T: ContentTransitionSymbolEffect & SymbolEffect>(
    _ effect: T, options: SymbolEffectOptions
) -> ContentTransition {
    .symbolEffect(effect, options: options)
}

@inline(never)
private func checkTransitions() -> Int32 {
    let options = SymbolEffectOptions.repeat(.continuous).speed(2)
    let automatic = transition(AutomaticSymbolEffect.automatic, options: options)
    guard automatic == .identity else { return 12 }
    let replace = transition(ReplaceSymbolEffect.upUp.wholeSymbol, options: .speed(1.5))
    guard replace == .opacity else { return 13 }
    let magic = transition(ReplaceSymbolEffect.replace.magic(fallback: .downUp), options: .default)
    guard magic == .opacity else { return 14 }
    guard ContentTransition.identity != .opacity else { return 15 }
    return 0
}

@_cdecl("OmniKitDirectCheck")
public func OmniKitDirectCheck() -> Int32 {
    if #available(iOS 16.0, *) {
        let effects = checkVariableColor()
        if effects != 0 { return effects }
        return checkTransitions()
    }
    return 16
}
