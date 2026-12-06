extension Array where Element == AnyObject {
    @_silgen_name("omnikit_make_unique")
    public mutating func omnikitMakeUnique() {
        reserveCapacity(count + 1)
    }
}

extension Array where Element == AnyObject {
    @_silgen_name("omnikit_create_buffer")
    public mutating func omnikitCreateBuffer(_ isUnique: Bool, _ minimumCapacity: Int, _ growForAppend: Bool) {
        reserveCapacity(minimumCapacity)
    }

    @_silgen_name("omnikit_append_element")
    public mutating func omnikitAppendElement(_ oldCount: Int, _ element: __owned AnyObject) {
        precondition(oldCount == count)
        append(element)
    }
}
