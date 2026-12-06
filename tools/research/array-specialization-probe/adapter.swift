extension Array where Element == AnyObject {
    @_silgen_name("omnikit_make_unique")
    public mutating func omnikitMakeUnique() {
        reserveCapacity(count + 1)
    }
}
