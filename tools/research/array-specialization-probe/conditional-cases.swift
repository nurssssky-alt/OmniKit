import Foundation
let good = NSArray(objects: NSString(string:"one"), NSString(string:"two"))
let bad = NSArray(objects: NSString(string:"one"), NSNumber(value:42))
var result: [NSString]? = ["old"]
let ok = [NSString]._conditionallyBridgeFromObjectiveC(good, result: &result)
print("good=\(ok) count=\(result?.count ?? -1)")
result = ["old"]
let failed = [NSString]._conditionallyBridgeFromObjectiveC(bad, result: &result)
print("bad=\(failed) result=\(result == nil ? "nil" : "set")")
let stringSource = NSArray(objects: NSString(string: "text"), NSString(string: "two"))
var strings: [String]?
let stringOK = [String]._conditionallyBridgeFromObjectiveC(stringSource, result: &strings)
print("strings=\(stringOK) value=\(strings?.first ?? "nil")")
let numberSource = NSArray(objects: NSNumber(value: 1), NSNumber(value: 2))
var numbers: [Int]?
let numberOK = [Int]._conditionallyBridgeFromObjectiveC(numberSource, result: &numbers)
print("numbers=\(numberOK) sum=\(numbers?.reduce(0, +) ?? -1)")
var anyValues: [Any]?
let anyOK = [Any]._conditionallyBridgeFromObjectiveC(bad, result: &anyValues)
print("any=\(anyOK) count=\(anyValues?.count ?? -1)")
var empty: [NSString]? = ["old"]
let emptyOK = [NSString]._conditionallyBridgeFromObjectiveC(NSArray(), result: &empty)
print("empty=\(emptyOK) count=\(empty?.count ?? -1)")
let nullSource = NSArray(objects: NSString(string: "text"), NSNull())
var optionalStrings: [String?]?
let optionalOK = [String?]._conditionallyBridgeFromObjectiveC(nullSource, result: &optionalStrings)
print("optional=\(optionalOK) count=\(optionalStrings?.count ?? -1) secondNil=\(optionalStrings.map { $0[1] == nil } ?? false)")
let nullOnly = NSArray(object: NSNull())
var nullableNull: [NSNull?]?
let nullOK = [NSNull?]._conditionallyBridgeFromObjectiveC(nullOnly, result: &nullableNull)
print("nullableNull=\(nullOK) isNil=\(nullableNull.map { $0[0] == nil } ?? false)")
var anyNull: [Any]?
let anyNullOK = [Any]._conditionallyBridgeFromObjectiveC(nullOnly, result: &anyNull)
print("anyNull=\(anyNullOK) isNSNull=\(anyNull.map { $0[0] is NSNull } ?? false)")
var nested: [String??]?
let nestedOK = [String??]._conditionallyBridgeFromObjectiveC(nullOnly, result: &nested)
let nestedShape = nested.map { value -> String in
    switch value[0] { case .none: return "outer-nil"; case .some(.none): return "inner-nil"; case .some(.some): return "value" }
} ?? "failed"
print("nested=\(nestedOK) shape=\(nestedShape)")
var optionalAny: [Any?]?
let optionalAnyOK = [Any?]._conditionallyBridgeFromObjectiveC(nullOnly, result: &optionalAny)
let optionalAnyNull = optionalAny.map { $0[0] is NSNull } ?? false
print("optionalAny=\(optionalAnyOK) isNSNull=\(optionalAnyNull)")
var triple: [String???]?
let tripleOK = [String???]._conditionallyBridgeFromObjectiveC(nullOnly, result: &triple)
let tripleShape = triple.map { value -> String in
    switch value[0] { case .none: return "outer-nil"; case .some(.none): return "middle-nil"; case .some(.some(.none)): return "inner-nil"; case .some(.some(.some)): return "value" }
} ?? "failed"
print("triple=\(tripleOK) shape=\(tripleShape)")
var nestedNull: [NSNull??]?
let nestedNullOK = [NSNull??]._conditionallyBridgeFromObjectiveC(nullOnly, result: &nestedNull)
let nestedNullShape = nestedNull.map { value -> String in
    switch value[0] { case .none: return "outer-nil"; case .some(.none): return "inner-nil"; case .some(.some): return "value" }
} ?? "failed"
print("nestedNull=\(nestedNullOK) shape=\(nestedNullShape)")
let fractional = NSArray(object: NSNumber(value: 1.5))
var integerFraction: [Int]?
let fractionOK = [Int]._conditionallyBridgeFromObjectiveC(fractional, result: &integerFraction)
print("fraction=\(fractionOK) value=\(integerFraction?.first ?? -1)")
let boolean = NSArray(object: NSNumber(value: true))
var booleanInts: [Int]?
let booleanOK = [Int]._conditionallyBridgeFromObjectiveC(boolean, result: &booleanInts)
print("boolInt=\(booleanOK) value=\(booleanInts?.first ?? -1)")
var conversionCount = 0
struct TaggedValue: _ObjectiveCBridgeable {
    let value: String
    func _bridgeToObjectiveC() -> NSString { value as NSString }
    static func _forceBridgeFromObjectiveC(_ source: NSString, result: inout TaggedValue?) {
        result = TaggedValue(value: source as String)
    }
    static func _conditionallyBridgeFromObjectiveC(_ source: NSString, result: inout TaggedValue?) -> Bool {
        conversionCount += 1
        if source == "reject" { result = nil; return false }
        result = TaggedValue(value: source as String)
        return true
    }
    static func _unconditionallyBridgeFromObjectiveC(_ source: NSString?) -> TaggedValue {
        TaggedValue(value: source as String? ?? "")
    }
}
var custom: [TaggedValue]?
let customOK = [TaggedValue]._conditionallyBridgeFromObjectiveC(stringSource, result: &custom)
print("customAfterBridge=\(conversionCount)")
print("custom=\(customOK) value=\(custom?.first?.value ?? "nil")")
print("customAfterAccess=\(conversionCount)")

var rejected: [TaggedValue]?
let rejectedOK = [TaggedValue]._conditionallyBridgeFromObjectiveC(NSArray(object: NSString(string: "reject")), result: &rejected)
print("customReject=\(rejectedOK) isNil=\(rejected == nil)")

conversionCount = 0
var partial: [TaggedValue]?
let partialOK = [TaggedValue]._conditionallyBridgeFromObjectiveC(
    NSArray(objects: NSString(string: "one"), NSString(string: "reject"), NSString(string: "three")),
    result: &partial
)
print("partial=\(partialOK) isNil=\(partial == nil) calls=\(conversionCount)")
conversionCount = 0
var lastRejected: [TaggedValue]?
let lastOK = [TaggedValue]._conditionallyBridgeFromObjectiveC(
    NSArray(objects: NSString(string: "one"), NSString(string: "two"), NSString(string: "reject")),
    result: &lastRejected
)
print("last=\(lastOK) isNil=\(lastRejected == nil) calls=\(conversionCount)")
var destroyedTokens = 0
final class LifetimeToken {
    deinit { destroyedTokens += 1 }
}
struct TrackedValue: _ObjectiveCBridgeable {
    let token: LifetimeToken
    func _bridgeToObjectiveC() -> NSString { "value" }
    static func _forceBridgeFromObjectiveC(_ source: NSString, result: inout TrackedValue?) {
        result = TrackedValue(token: LifetimeToken())
    }
    static func _conditionallyBridgeFromObjectiveC(_ source: NSString, result: inout TrackedValue?) -> Bool {
        if source == "reject" { result = nil; return false }
        result = TrackedValue(token: LifetimeToken())
        return true
    }
    static func _unconditionallyBridgeFromObjectiveC(_ source: NSString?) -> TrackedValue {
        TrackedValue(token: LifetimeToken())
    }
}
autoreleasepool {
    var failed: [TrackedValue]?
    let success = [TrackedValue]._conditionallyBridgeFromObjectiveC(
        NSArray(objects: NSString(string: "one"), NSString(string: "reject")), result: &failed
    )
    precondition(!success && failed == nil)
}
print("partialReleased=\(destroyedTokens)")
