import Synchronization

final class Item {}
final class Holder {
    let lock: Mutex<Item>
    init(_ item: Item) { lock = Mutex(item) }
}

weak var reference: Item?
do {
    let item = Item()
    reference = item
    let holder = Holder(item)
    precondition(holder.lock.withLock { $0 === item })
}
precondition(reference == nil, "mutex leaked its stored value")
print("PASS: mutex releases stored object")
