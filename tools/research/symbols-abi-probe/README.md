# Symbols ABI name fixture

Research only. The fixture source is the opt-in partial adapter at `Tweaks/Compatibility/Symbols/Symbols.swift`. It reproduces selected imports from the installed app corpus, including the 16 Symbols imports recorded in Claude's main executable. Symbol-name coverage alone does not establish full ABI or rendering compatibility.

The manually dispatched Symbols ABI workflow builds the rootless compatibility libraries package. From the repository root, run `sh tools/research/symbols-abi-probe/test-package.sh packages/<package>.deb` to check a local build. The check requires `dpkg-deb` and `llvm-objdump` (via Xcode on macOS). It reads the arm64 export trie inside the package and reports missing strong imports per executable.

- `expected-symbols.txt` records 16 imports from Sora's `NoFace.framework/NoFace`.
- `claude.txt` and `claude-widget.txt` record 16 and 21 imports from the main executable and widget of Claude 1.261204.19. The three lists contain 28 distinct names.

`./test-build.sh` remains a standalone Sora smoke test on macOS. It accepts a custom iOS SDK path through `SDK`.

`./test-variable-color-device.sh` compares the value semantics of the fixture's `VariableColorSymbolEffect` with the native Symbols framework on macOS 26.7.1, then runs the same contract against an owned fixture on iPadOS 16.7.16. It covers distinct option states, equality, idempotence, overriding and independent option ordering. The fixture now exports all seven Symbols names imported by Xonora's main executable, including four previously missing variable-color names. It does not render animations, reproduce Apple's private configuration representation, verify iOS 18 semantics, or provide SwiftUI integration; the remaining effects and options are still placeholders.
