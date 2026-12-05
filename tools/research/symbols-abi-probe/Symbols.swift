// Research fixture only: these types do not implement Apple Symbols behavior.
public protocol SymbolEffect: Hashable {
    var configuration: SymbolEffectConfiguration { get }
}

public struct SymbolEffectConfiguration: Hashable {
    public init() {}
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
