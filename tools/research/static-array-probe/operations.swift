import Foundation

@inline(never) func values() -> [String] { ["alpha", "beta", "gamma"] }
let original = values()
var changed = original
changed.append("delta")
precondition(original == ["alpha", "beta", "gamma"])
precondition(changed == ["alpha", "beta", "gamma", "delta"])
changed[0] = "changed"
precondition(original[0] == "alpha" && changed[0] == "changed")
let filtered = original.filter { $0.count > 4 }
precondition(filtered == ["alpha", "gamma"])
print("PASS: static array copy, mutation and filtering")
