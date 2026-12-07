# Symbols ABI name fixture

Research only. This deliberately minimal fixture reproduces the names of 16 Symbols imports recorded in the installed Sora binary. Most effects remain placeholders and it must not be used as a replacement framework. Symbol-name coverage alone does not establish ABI or functional compatibility.

Run `./test-build.sh` on the Mac with Xcode, the existing iOS 16.5 Theos SDK, `swiftc` and `nm`. Override `SDK` if the SDK is installed elsewhere. The test only compares symbol names and does not run code on the iPad.

`./test-variable-color-device.sh` compares the value semantics of the fixture's `VariableColorSymbolEffect` with the native Symbols framework on macOS 26.7.1, then runs the same contract against an owned fixture on iPadOS 16.7.16. It covers distinct option states, equality, idempotence, overriding and independent option ordering. The fixture now exports all seven Symbols names imported by Xonora's main executable, including four previously missing variable-color names. It does not render animations, reproduce Apple's private configuration representation, verify iOS 18 semantics, or provide SwiftUI integration; the remaining effects and options are still placeholders.
