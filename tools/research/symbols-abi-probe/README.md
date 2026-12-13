# Symbols and SwiftUI compatibility tests

Research only. The fixture source is the opt-in partial adapter at `Tweaks/Compatibility/Symbols/Symbols.swift`. It reproduces selected imports from the installed app corpus, including the 16 Symbols imports recorded in Claude's main executable. Symbol-name coverage alone does not establish full ABI or rendering compatibility.

The manually dispatched Symbols ABI workflow builds the rootless compatibility libraries package. From the repository root, run `sh tools/research/symbols-abi-probe/test-package.sh packages/<package>.deb` to check a local build. The check requires `dpkg-deb` and `llvm-objdump` (via Xcode on macOS). It reads the arm64 export trie inside the package and reports missing strong imports per executable.

- `expected-symbols.txt` records 16 imports from Sora's `NoFace.framework/NoFace`.
- `claude.txt` and `claude-widget.txt` record 16 and 21 imports from the main executable and widget of Claude 1.261204.19. The three lists contain 28 distinct names.

`./test-build.sh` remains a standalone Sora smoke test on macOS. It accepts a custom iOS SDK path through `SDK`.

`test-variable-color-host.sh` checks 27 variable-color combinations and compares the effects client against native macOS. The older `test-variable-color-device.sh` builds directly against our Swift module.

## Independent SDK client

The five SDK clients now link the separately packaged
`libOmniKitSwiftMetadata.dylib`. The link check verifies that the new
metadata lookup comes from that library and that the older entry points stay
bound to system SwiftCore. Additional clients check the providers at runtime.
This tests explicitly linked clients, and does not change existing app imports.

The workflow compiles the effects, transition, array and combined clients with Xcode 16.4 against the unmodified iOS 18.5 SDK. It requires all 28 recorded Symbols imports in the effects object and records native results on macOS and, when available, the iOS 18 simulator. Set `clients_only` to skip packaging when testing a local build. Use artifacts from the same reviewed commit.

Use Linux with Theos, the iOS 16.5 SDK, Clang, LLD, LLVM tools, dpkg and ldid. Build the libraries-only package or download it from the workflow. Run from the project root with the test iPad accessible via `ssh ipad`.

```sh
work=$(mktemp -d)
gh run download <run-id> -D "$work"
bash tools/research/symbols-abi-probe/test-sdk-device.sh "$work"/compatibility-libraries/*.deb "$work/sdk-clients"
```

For static arrays, select `static_arrays` in the manual workflow and add `--static-arrays` before the package path in the test command. The equivalent local package needs both `OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1` and `OMNIKIT_EXPERIMENTAL_STATIC_ARRAYS=1`. See [storage limitations](../static-array-probe/README.md#explicitly-linked-arm64-clients).

To verify a build without SSH, run `link-sdk-clients.sh` with the same arguments and a new output directory as the last argument. The script checks iOS 18.0 deployment, SDK 18.5, the actual imports of each object, providers in the linked executable and the literal storage relocations. It stages only the owned executables and their required adapters.

The script links owned objects as iOS 18 executables, checks their providers, and runs them as mobile in a temporary directory. It links the packaged arm64 metadata library and permits only optional Swift overlay markers to remain weak. The negative control requires the missing Symbols error before entry. The positive test exposes only the packaged Symbols framework to this process. The transition client explicitly links the separate SwiftUI adapter, while identity and opacity still come from the system. Rendering, unrelated SwiftUI calls and deployment into installed apps are outside this test.

## Deployment comparison, 2026-12-13

With static arrays enabled, use artifacts containing the three Apple-linked
controls and their matching objects. The test signs temporary copies of the
owned controls. On iPad6,4 running 16.7.16, [run 48991536736](https://github.com/nurssssky-alt/OmniKit/actions/runs/48991536736)
provided package 0.0.1-1+debug with SHA-256
`d5fbe851d82dbbab8be830f92b72446c31d6e5e4716b465e569752e88d1f7f7f`.
The native iOS 16 target passed. Both later targets failed on the missing
Context2 lookup. Linking their objects with the packaged adapters produced
the same array test output as the iOS 16 control. The reverse bridge imports
in the stress test resolved to Foundation. The package was extracted only.

## Device evidence, 2026-12-12

The [arm64 build and link check](https://github.com/nurssssky-alt/OmniKit/actions/runs/48984184691) produced package `0.0.1-1+debug` with SHA-256 `83b744169d5a60e2d15a8c2d66782efa913fbec96de82337dd4bc1dc259a795a`. All 11 packaged dylibs contained only arm64. The five SDK clients imported 59 distinct Symbols names. The clients and both provider controls passed on iPad6,4 running iPadOS 16.7.16 after local extraction. SpringBoard kept its PID and the installed OmniKit version remained `0.0.1-34+debug`.

The [first reference run](https://github.com/nurssssky-alt/OmniKit/actions/runs/48980821441) produced identical iOS 18 simulator and macOS results. Local package `0.0.1-10+debug` (SHA-256 `dd29b13e195f0f1a45b17bf70b3c879531fc17785977b3a65994f0dc16e250b1`) passed the missing-framework control, all effect comparisons, optional metadata round trip, and the automatic, replace and magic transition checks.

The [Linux package](https://github.com/nurssssky-alt/OmniKit/actions/runs/48982559157) passed the effects and transition checks on the iPad. The [static arrays build](https://github.com/nurssssky-alt/OmniKit/actions/runs/48983405442) passed all five clients using package `0.0.1-1+debug` (SHA-256 `1726920cc26042934e9b858f851734560a28fde6550e7afbd21f316ffaf29c8e`). The combined client exercised 27 variable-color combinations, static strings and three SwiftUI transitions in one process.

All five SDK clients also completed ten times each with local packages `0.0.1-16+debug` and `0.0.1-17+debug`. The latter was a clean `ARCHS=arm64` build (SHA-256 `3ba98b02b33a06fed546e526c8e377e4feb0a16bf7f2bdd49bf5c267312ca203`). Clean the libraries-only target before changing architectures, since Theos can reuse unrelated multi-architecture libraries from earlier builds. The SpringBoard PID was unchanged before and after each series. No SpringBoard hook was enabled.

### Local Symbols dependency on iPadOS 16.7.16 (2026-12-13)

Use cctools `install_name_tool` and `ldid` on PATH with system LLD 23.1.5.
The link script builds two arm64 executables from the same iOS 18
`effects.o`, compares their undefined bindings and checks both strong
load commands. Only the private adapter copy gets a local install name.

Both standard and `--static-arrays` device runs passed on iPad6,4 with
[run 48991536736](https://github.com/nurssssky-alt/OmniKit/actions/runs/48991536736)
package `0.0.1-1+debug`. The absolute system dependency failed before
main with missing Symbols. The client linked to
`@rpath/local/Symbols.framework/Symbols` exited successfully with output
identical to `native.txt` without setting loader variables. These are
command-line clients launched as mobile. This checks build-time linkage
only and leaves existing applications and installed packages unchanged.

### Repeat a device run without rebuilding

Keep the output directory from `link-sdk-clients.sh` including
`clients.sha256`. For a stage generated with static arrays, run

```sh
bash tools/research/symbols-abi-probe/test-sdk-device.sh --prebuilt --static-arrays "$stage" "$work/sdk-clients"
```

Omit `--static-arrays` for the two-client stage. This mode only needs
`native.txt` from the SDK clients directory. It copies the owned clients
and dependencies, checks hashes before transfer, then compares device
hashes before, between and after the two launches. It never links or signs.
Each client must report missing system Symbols on the first launch.
The second uses the existing process-local framework search setting.

On 2026-12-13, iPad6,4 (16.7.16) passed twice with the same frozen
effects, transition and combined executables from the SDK objects and
package above. The two-client stage also passed. This covers command-line
clients that honor the launch setting and already have the other required
adapters. It does not establish support for Home Screen launches.
