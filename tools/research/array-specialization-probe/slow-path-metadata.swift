@_cdecl("omnikit_anyobject_metadata")
public func metadata() -> UnsafeRawPointer {
    unsafeBitCast(AnyObject.self, to: UnsafeRawPointer.self)
}
