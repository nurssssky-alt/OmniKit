# Symbols compatibility adapter

This opt-in adapter exports the `Symbols` Swift types and members observed in Claude's main executable and the existing SF Symbols probes. It is included only in experimental compatibility builds; it is not a drop-in implementation of Apple's rendering framework.

The adapter preserves value semantics for the implemented effect configuration types. iPadOS 16 SwiftUI has no native symbol-effect renderer, so this library only advances loader compatibility and cannot promise visible animations or complete SwiftUI behavior. Keep it out of normal packages until app-scoped injection and the remaining Swift runtime dependencies pass device validation.

Build with `OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1`. Its install name matches the absent system `Symbols.framework/Symbols` image, while the package file is stored under `/Library/OmniKit` for the opt-in launch adapter.
