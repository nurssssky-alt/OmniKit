// Research fixture only: these types do not implement Apple Symbols behavior.
public protocol SymbolEffect: Hashable {
    var configuration: SymbolEffectConfiguration { get }
}

public struct SymbolEffectConfiguration: Hashable {
    fileprivate var kind: UInt8 = 0
    fileprivate var iteration: UInt8 = 0
    fileprivate var direction: UInt8 = 0
    fileprivate var inactiveLayers: UInt8 = 0
    public init() {}
}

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
        result.kind = 1
        result.iteration = iteration
        result.direction = direction
        result.inactiveLayers = inactiveLayers
        return result
    }
}

public extension SymbolEffect where Self == VariableColorSymbolEffect {
    static var variableColor: VariableColorSymbolEffect { VariableColorSymbolEffect() }
}

public struct WiggleSymbolEffect: SymbolEffect {
    @usableFromInline internal init() {}
    public var configuration: SymbolEffectConfiguration { .init() }
}

public struct ReplaceSymbolEffect: SymbolEffect {
    @usableFromInline internal init() {}
    public var configuration: SymbolEffectConfiguration { .init() }
}

public struct AutomaticSymbolEffect: SymbolEffect {
    @usableFromInline internal init() {}
    public var configuration: SymbolEffectConfiguration { .init() }
}

public struct SymbolEffectOptions: Hashable {
    public struct RepeatBehavior: Hashable {
        public static var continuous: Self { .init() }
    }
    public static var `default`: Self { .init() }
    public static func speed(_ speed: Double) -> Self { .init() }
    public static func `repeat`(_ behavior: RepeatBehavior) -> Self { .init() }
}
