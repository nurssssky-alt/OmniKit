import Symbols

// Exercise resilient values, generic witnesses and existential dispatch.
// Record equality relationships rather than process-specific hash values.
@inline(never)
func configuration(_ effect: any SymbolEffect) -> SymbolEffectConfiguration {
    effect.configuration
}

@inline(never)
func boxed(_ value: ReplaceSymbolEffect?) -> Any {
    value as Any
}

@inline(never)
func compare<E: SymbolEffect>(_ label: String, _ left: E, _ right: E) {
    let a = configuration(left)
    let b = configuration(right)
    precondition(a == left.configuration && b == right.configuration)
    if left == right { precondition(left.hashValue == right.hashValue) }
    if a == b { precondition(a.hashValue == b.hashValue) }
    print(label, left == right, a == b)
}

print("entered effects client")
let base = ReplaceSymbolEffect.replace
let down = ReplaceSymbolEffect.downUp
let up = ReplaceSymbolEffect.upUp
let off = ReplaceSymbolEffect.offUp
precondition(boxed(down) as? ReplaceSymbolEffect == down)
compare("default/down", base, down)
compare("default/up", base, up)
compare("default/off", base, off)
compare("default/layer", base, base.byLayer)
compare("default/whole", base, base.wholeSymbol)
compare("down/up", down, up)
compare("up/off", up, off)
compare("down/instance", down, base.downUp)
compare("up/instance", up, base.upUp)
compare("off/instance", off, base.offUp)
compare("whole/override", down.wholeSymbol, up.byLayer.downUp.wholeSymbol)
compare("whole/direction", down.wholeSymbol, base.wholeSymbol.downUp)
compare("layer/whole", off.byLayer, off.wholeSymbol)

let magic = base.magic(fallback: down)
compare("magic/same", magic, base.magic(fallback: down))
compare("magic/receiver", magic, up.magic(fallback: down))
compare("magic/scope", magic, base.wholeSymbol.magic(fallback: down))
compare("magic/fallback", magic, base.magic(fallback: off))
compare("magic/fallback-scope", magic, base.magic(fallback: down.wholeSymbol))
compare("magic/both", off.wholeSymbol.magic(fallback: up), down.magic(fallback: up))
print("magic/plain", configuration(magic) == configuration(down))

let color = VariableColorSymbolEffect.variableColor
compare("color/iterative", color, color.iterative)
compare("color/cumulative", color.iterative, color.cumulative)
compare("color/override", color.cumulative.iterative, color.iterative)
let automatic = AutomaticSymbolEffect.automatic
let wiggle = WiggleSymbolEffect.wiggle
compare("automatic", automatic, .automatic)
compare("wiggle", wiggle, .wiggle)
print("automatic/wiggle", configuration(automatic) == configuration(wiggle))
print("automatic/replace", configuration(automatic) == configuration(base))

let options = SymbolEffectOptions.default
let continuous = SymbolEffectOptions.repeat(.continuous)
print("options/unit", options == .speed(1))
print("options/speed", options == .speed(2))
print("options/continuous", continuous == options)
print("options/repeat", continuous == .repeat(.continuous))
print("options/combine", continuous.speed(2) == SymbolEffectOptions.speed(2).repeat(.continuous))
print("options/reset", continuous.speed(2).speed(1) == continuous)
print("PASS: effects client")
