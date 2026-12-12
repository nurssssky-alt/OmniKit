import Dispatch
import Foundation

// Keep the optimized literals out of the callers. Check the object imports
// during the SDK build so a heap-only compiler fallback cannot pass unnoticed.
@inline(never)
func names() -> [String] {
    ["zero", "один", "two", "three", "four", "five", "six", "seven"]
}

@inline(never)
func scores() -> [Int] {
    [0, -17, 200, Int.min, Int.max, 129, 1, -3]
}

@inline(never)
func checkConcurrentReads() {
    let source = names()
    let values = scores()
    let strings = source as NSArray
    let integers = values as NSArray
    // Race the first deferred access on both shared bridges. Each worker
    // also constructs a fresh bridge of the same immutable input.
    DispatchQueue.concurrentPerform(iterations: 128) { iteration in
        let index = iteration % source.count
        precondition((strings[index] as? String) == source[index])
        precondition((integers[index] as? Int) == values[index])
        let local = source as NSArray
        precondition((local[index] as? String) == source[index])
    }
    precondition(strings.count == 8 && integers.count == 8)
}

@inline(never)
func checkCopies() {
    let original = names()
    let snapshot = original as NSArray
    var edited = original
    edited[1] = "changed"
    edited.append("eight")
    let next = edited as NSArray
    edited.removeAll()
    precondition(original[1] == "один" && (snapshot[1] as? String) == "один")
    precondition(next.count == 9 && (next[1] as? String) == "changed")
    let slice = Array(original[1...3]) as NSArray
    precondition(slice.count == 3 && (slice[2] as? String) == "three")
    let restored = snapshot as! [String]
    precondition(restored == original)
    let mutable = snapshot.mutableCopy() as! NSMutableArray
    mutable.removeLastObject()
    precondition(mutable.count == 7 && snapshot.count == 8)
}

@inline(never)
func checkReverseBridges() {
    let original = names()
    let snapshot = original as NSArray
    var converted: [String]?
    precondition([String]._conditionallyBridgeFromObjectiveC(snapshot, result: &converted))
    precondition(converted == original)
    precondition([String]._unconditionallyBridgeFromObjectiveC(snapshot) == original)
    precondition([String]._unconditionallyBridgeFromObjectiveC(nil).isEmpty)

    // The failed conversion must clear a previously populated result.
    let mixed = NSArray(objects: "valid" as NSString, NSNumber(value: 42))
    precondition(![String]._conditionallyBridgeFromObjectiveC(mixed, result: &converted))
    precondition(converted == nil)
    print("PASS: native conditional and unconditional NSArray bridges")
}

@inline(never)
func checkObjectLifetime() {
    weak var tracked: NSObject?
    autoreleasepool {
        let held: NSArray = autoreleasepool {
            let item = NSObject()
            tracked = item
            return [item] as NSArray
        }
        precondition(tracked != nil && (held[0] as AnyObject) === tracked)
        let foreign = NSArray(object: held[0])
        let converted = foreign as! [NSObject]
        let roundTrip = converted as NSArray
        precondition((roundTrip[0] as AnyObject) === tracked)
    }
    precondition(tracked == nil)
}

checkConcurrentReads()
checkCopies()
checkReverseBridges()
checkObjectLifetime()
print("PASS: concurrent reads, copies, slices, round trips and object lifetime")
