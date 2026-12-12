// Partial ABI adapter for the public Symbols module. It carries effect values;
// rendering remains the responsibility of an OS framework that iPadOS 16 lacks.

public struct SymbolEffectConfiguration: Hashable, Sendable {
    fileprivate enum Kind: Hashable, Sendable {
        case unspecified, variableColor, replace, magicReplace, automatic, wiggle
    }

    fileprivate var kind: Kind = .unspecified
    fileprivate var iteration: UInt8 = 0
    fileprivate var direction: UInt8 = 0
    fileprivate var inactiveLayers: UInt8 = 0

    public init() {}
}

public protocol SymbolEffect: Hashable, Sendable {
    var configuration: SymbolEffectConfiguration { get }
}

@_marker public protocol ContentTransitionSymbolEffect {}

public struct VariableColorSymbolEffect: SymbolEffect {
    private var iteration: UInt8 = 0
    private var direction: UInt8 = 0
    private var inactiveLayers: UInt8 = 0

    @usableFromInline internal init() {}

    public var iterative: Self { var copy = self; copy.iteration = 1; return copy }
    public var cumulative: Self { var copy = self; copy.iteration = 2; return copy }
    public var reversing: Self { var copy = self; copy.direction = 1; return copy }
    public var nonReversing: Self { var copy = self; copy.direction = 2; return copy }
    public var hideInactiveLayers: Self { var copy = self; copy.inactiveLayers = 1; return copy }
    public var dimInactiveLayers: Self { var copy = self; copy.inactiveLayers = 2; return copy }

    public var configuration: SymbolEffectConfiguration {
        var result = SymbolEffectConfiguration()
        result.kind = .variableColor
        result.iteration = iteration
        result.direction = direction
        result.inactiveLayers = inactiveLayers
        return result
    }
}

public struct WiggleSymbolEffect: SymbolEffect {
    @usableFromInline internal init() {}
    public var configuration: SymbolEffectConfiguration {
        var result = SymbolEffectConfiguration()
        result.kind = .wiggle
        return result
    }
}

public struct ReplaceSymbolEffect: SymbolEffect, ContentTransitionSymbolEffect {
    private var variant: UInt8 = 0
    private var scope: UInt8 = 0

    public init() {}

    public static var downUp: Self { Self(variant: 1) }
    public static var offUp: Self { Self(variant: 2) }
    public static var upUp: Self { Self(variant: 3) }

    public var downUp: Self { Self(variant: 1, scope: scope) }
    public var offUp: Self { Self(variant: 2, scope: scope) }
    public var upUp: Self { Self(variant: 3, scope: scope) }
    public var byLayer: Self { Self(variant: variant, scope: 1) }
    public var wholeSymbol: Self { Self(variant: variant, scope: 2) }

    public var configuration: SymbolEffectConfiguration {
        var result = SymbolEffectConfiguration()
        result.kind = .replace
        result.iteration = variant
        result.direction = scope
        return result
    }

    public func magic(fallback: ReplaceSymbolEffect) -> MagicReplace {
        MagicReplace(fallback: fallback)
    }

    private init(variant: UInt8, scope: UInt8 = 0) {
        self.variant = variant
        self.scope = scope
    }

    public struct MagicReplace: SymbolEffect, ContentTransitionSymbolEffect {
        private var fallback: ReplaceSymbolEffect

        @usableFromInline internal init(fallback: ReplaceSymbolEffect) {
            self.fallback = fallback
        }

        public var configuration: SymbolEffectConfiguration {
            var result = fallback.configuration
            result.kind = .magicReplace
            return result
        }
    }
}

public struct AutomaticSymbolEffect: SymbolEffect, ContentTransitionSymbolEffect {
    @usableFromInline internal init() {}
    public var configuration: SymbolEffectConfiguration {
        var result = SymbolEffectConfiguration()
        result.kind = .automatic
        return result
    }
}

public struct SymbolEffectOptions: Hashable, Sendable {
    public struct RepeatBehavior: Hashable, Sendable {
        @usableFromInline internal init() {}
        public static var continuous: Self { .init() }
    }

    private var speedValue: Double = 1
    private var repeatsContinuously = false

    @usableFromInline internal init() {}

    public static var `default`: Self { .init() }
    public static func speed(_ speed: Double) -> Self { Self.default.speed(speed) }
    public static func `repeat`(_ behavior: RepeatBehavior) -> Self { Self.default.repeat(behavior) }

    public func speed(_ speed: Double) -> Self {
        var result = self
        result.speedValue = speed
        return result
    }

    public func `repeat`(_ behavior: RepeatBehavior) -> Self {
        // Continuous is the only repeat behavior in the supported import set.
        var result = self
        result.repeatsContinuously = true
        return result
    }
}

public extension SymbolEffect where Self == VariableColorSymbolEffect {
    static var variableColor: VariableColorSymbolEffect { VariableColorSymbolEffect() }
}

public extension SymbolEffect where Self == WiggleSymbolEffect {
    static var wiggle: WiggleSymbolEffect { WiggleSymbolEffect() }
}

public extension SymbolEffect where Self == ReplaceSymbolEffect {
    static var replace: ReplaceSymbolEffect { ReplaceSymbolEffect() }
}

public extension SymbolEffect where Self == AutomaticSymbolEffect {
    static var automatic: AutomaticSymbolEffect { AutomaticSymbolEffect() }
}
