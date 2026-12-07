import Symbols

let base = VariableColorSymbolEffect.variableColor
let iterations = [base, base.iterative, base.cumulative]
let values = iterations.flatMap { iteration in
    [iteration, iteration.reversing, iteration.nonReversing].flatMap { direction in
        [direction, direction.hideInactiveLayers, direction.dimInactiveLayers]
    }
}
precondition(values.count == 27 && Set(values).count == 27, "effect options must remain distinct")
precondition(Set(values.map(\.configuration)).count == 27, "configuration must preserve options")
precondition(base.iterative.iterative == base.iterative, "repeated iteration must be idempotent")
precondition(base.iterative.cumulative == base.cumulative, "last iteration mode must win")
precondition(base.cumulative.iterative == base.iterative, "last iteration mode must win")
precondition(base.reversing.nonReversing == base.nonReversing, "last direction must win")
precondition(base.hideInactiveLayers.dimInactiveLayers == base.dimInactiveLayers, "last layer option must win")
precondition(base.iterative.reversing.dimInactiveLayers == base.dimInactiveLayers.reversing.iterative, "independent options must commute")
for left in values {
    for right in values {
        precondition((left == right) == (left.configuration == right.configuration), "effect and configuration equality differ")
    }
}
print("PASS: variable color value semantics")
