# Symbols and SwiftUI compatibility tests

Research only. The fixture source is the opt-in partial adapter at `Tweaks/Compatibility/Symbols/Symbols.swift`. It reproduces selected imports from the installed app corpus, including the 16 Symbols imports recorded in Claude's main executable. Symbol-name coverage alone does not establish full ABI or rendering compatibility.

The manually dispatched Symbols ABI workflow builds the rootless compatibility libraries package. From the repository root, run `sh tools/research/symbols-abi-probe/test-package.sh packages/<package>.deb` to check a local build. The check requires `dpkg-deb` and `llvm-objdump` (via Xcode on macOS). It reads the arm64 export trie inside the package and reports missing strong imports per executable.

- `expected-symbols.txt` records 16 imports from Sora's `NoFace.framework/NoFace`.
- `claude.txt` and `claude-widget.txt` record 16 and 21 imports from the main executable and widget of Claude 1.261204.19. The three lists contain 28 distinct names.

`./test-build.sh` remains a standalone Sora smoke test on macOS. It accepts a custom iOS SDK path through `SDK`.

`test-variable-color-host.sh` checks 27 variable-color combinations and compares the effects client against native macOS. The older `test-variable-color-device.sh` builds directly against our Swift module.

## Independent SDK client

The workflow compiles the effects, transition, array and combined clients with Xcode 16.4 against the unmodified iOS 18.5 SDK. It requires all 28 recorded Symbols imports in the effects object and records native results on macOS and, when available, the iOS 18 simulator. Set `clients_only` to skip packaging when testing a local build. Use artifacts from the same reviewed commit.

Use Linux with Theos, the iOS 16.5 SDK, Clang, LLD, LLVM tools, dpkg and ldid. Build the libraries-only package or download it from the workflow. Run from the project root with the test iPad accessible via `ssh ipad`.

```sh
work=$(mktemp -d)
gh run download <run-id> -D "$work"
bash tools/research/symbols-abi-probe/test-sdk-device.sh "$work"/compatibility-libraries/*.deb "$work/sdk-clients"
```

For static arrays, select `static_arrays` in the manual workflow and add `--static-arrays` before the package path in the test command. The equivalent local package needs both `OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1` and `OMNIKIT_EXPERIMENTAL_STATIC_ARRAYS=1`. See [storage limitations](../static-array-probe/README.md#explicitly-linked-arm64-clients).

To verify a build without SSH, run `link-sdk-clients.sh` with the same arguments and a new output directory as the last argument. The script checks iOS 18.0 deployment, SDK 18.5, the actual imports of each object, providers in the linked executable and the literal storage relocations. It stages only the owned executables and their required adapters.

The script links owned objects as iOS 18 executables, checks their providers, and runs them as mobile in a temporary directory. It links the existing arm64 metadata probe and permits only optional Swift overlay markers to remain weak. The negative control requires the missing Symbols error before entry. The positive test exposes only the packaged Symbols framework to this process. The transition client explicitly links the separate SwiftUI adapter, while identity and opacity still come from the system. Rendering, unrelated SwiftUI calls and deployment into installed apps are outside this test.

On 2026-12-12, [run 48980821441](https://github.com/nurssssky-alt/OmniKit/actions/runs/48980821441) produced identical iOS 18 simulator and macOS results. On iPad6,4 with iPadOS 16.7.16, local package `0.0.1-10+debug` (SHA-256 `dd29b13e195f0f1a45b17bf70b3c879531fc17785977b3a65994f0dc16e250b1`) passed the missing-framework control, all effect comparisons, optional metadata round trip, and the automatic, replace and magic transition checks. The package was extracted locally for testing.

The [Linux package](https://github.com/nurssssky-alt/OmniKit/actions/runs/48982559157) also passed the effects and transition checks on the iPad. Five [Xcode SDK objects](https://github.com/nurssssky-alt/OmniKit/actions/runs/48983405442) linked with the local arm64-only storage package `0.0.1-16+debug` (SHA-256 `bb8671f5c45f1f143a4c614574f23aa6d6e9bc47a0e61fbed14c18a2f4c85726`). All five completed ten times each. The combined client exercised 27 variable-color combinations, static strings and three SwiftUI transitions in one process. The SpringBoard PID remained unchanged during those 50 launches. No SpringBoard hook was enabled.
