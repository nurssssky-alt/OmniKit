# SwiftUI symbol transitions

`Tweaks/Compatibility/SwiftUI/SymbolContentTransition.swift` holds the experimental adapter. Its `ContentTransition.symbolEffect` replacement declares the observed system symbol name through `@_silgen_name` while the caller keeps the system type and value witnesses. An automatic effect degrades to `.identity` and all others to `.opacity`, because SwiftUI 16 cannot express symbol timing or layer options. Adoption is opt-in through `OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1` for the separate library or `OMNIKIT_DIRECT_TEST=1` for the same module test, where the `Symbols` import is skipped. See the [direct test](../../../tools/research/symbols-abi-probe/direct/README.md).

Verification covers in-process value comparison only and no launch settings are required. Nothing is rendered and no iOS 18 ABI or third-party app compatibility is claimed.
