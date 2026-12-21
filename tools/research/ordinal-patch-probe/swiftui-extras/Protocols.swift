// Swift 5.8 declarations of Swift 6 SwiftUI protocols. The Swift runtime
// reads these descriptors when resolving protocol conformances; zero-data
// stubs made swift_getAssociatedTypeWitness fatal-error. The mangling depends
// only on module, name and associated type names.
public protocol Transition {
    associatedtype Body
}
public protocol TextAttribute {}
public protocol TextRenderer {}
public protocol PresentationSizing {}
public protocol ContainerValueKey {
    associatedtype Value
}
public protocol TransactionKey {
    associatedtype Value
}
public protocol UIGestureRecognizerRepresentable {
    associatedtype UIGestureRecognizerType
    associatedtype Coordinator
}
public protocol UITraitBridgedEnvironmentKey {}
public protocol CoordinateSpaceProtocol {}
