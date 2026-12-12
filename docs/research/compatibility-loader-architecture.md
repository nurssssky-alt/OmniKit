# Compatibility loader architecture

Research status on 2026-12-12. Tests used temporary command-line clients on iPad6,4 running iPadOS 16.7.16 through the existing `ssh ipad` alias. No package was installed. Neither Claude nor SpringBoard was launched. The iPhone was not used.

## What the evidence says

Compatibility failures fall into different layers and need different fixes:

| Failure | Example in the current corpus | Required kind of support |
| --- | --- | --- |
| Missing image | `Symbols.framework`, `libswiftObservation`, `libswiftSynchronization` | A real image with the required exports and compatible behavior, made visible to the process before its imports bind |
| Missing symbol in an existing image | Claude's strong `__StaticArrayStorage` import from `libswiftCore` | Resolve that import to a compatible implementation before dyld finishes binding |
| API or ABI behavior difference | New Swift collection/runtime entry points | Implement the actual calling convention, metadata, ownership, concurrency and behavior, not just an exported name |
| Runtime semantic difference | New OS framework behavior | A feature-specific adapter, with explicit supported cases and fallback behavior |

Claude's recorded launch attempts advance through missing images only when temporary libraries are supplied, then stop at `_$ss20__StaticArrayStorageCN` bound to `/usr/lib/swift/libswiftCore.dylib`. The app has not reached its entry point in those observations. Static inventories also find Synchronization imports in the main executable and extensions; satisfying the main executable alone is not a whole-bundle result.

The host `test-bridge-host.sh` provides a useful negative and positive control: preloading the materializing bridge alone leaves the owned fixture failing at `NSArray` element access; a debugger redirect of that fixture's Foundation bridge binding makes the tested `String` and `Int` cases pass. The fixture executable remains unchanged. This is macOS x86_64 evidence only. It demonstrates that adding an image and changing an import's provider are separate operations; it is not a production resolver or evidence of iOS behavior. Apple's linker documentation describes the default two-level namespace as recording the library for each reference, which dyld then uses for resolution ([ld documentation](https://github.com/apple-oss-distributions/ld64/blob/main/doc/man/man1/ld-classic.1)).

The device-free `tools/research/static-array-probe/test-ios-arm64-linkage.sh` cross-compiles the owned String-array client with Xcode 26.6 and the iPhoneOS 26.5 SDK for arm64, minimum iOS 18.0, then checks the Mach-O platform, imports and fixups. In this artifact the Foundation bridge remains bound to Foundation and `_$ss20__StaticArrayStorageCN` is bound to `libswiftCore`, provider ordinal 4. This verifies that the host experiment is modeling two separate bindings in an iOS-targeted artifact; it does not execute the binary, test iPadOS 16, inspect Claude's current build, or prove that an iOS loader hook can change that provider. Clang emits an incompatible-sysroot warning during the cross-link, so the script verifies `LC_BUILD_VERSION` with `vtool` rather than treating a successful compiler exit as platform proof.

The Swift runtime source explains why an alias or empty stub is not enough. `__StaticArrayStorage` has no generic element type; static arrays are restricted to non-verbatim-bridged elements, and their Foundation bridge uses a generic `__SwiftDeferredStaticNSArray<Element>` path to materialize bridged objects ([storage implementation](https://github.com/swiftlang/swift/blob/swift-6.2-RELEASE/stdlib/public/core/ContiguousArrayBuffer.swift), [NSArray bridge](https://github.com/swiftlang/swift/blob/swift-6.2-RELEASE/stdlib/public/core/SwiftNativeNSArray.swift)). The existing empty-storage alias breaks element access, while the bare dynamic Objective-C subclass failed in the local fixture. Neither belongs in production.

`DYLD_INSERT_LIBRARIES` configures image loading; it does not, by itself, retarget an import that is bound to another library ordinal. Apple's current dyld source also obtains separate AMFI policy flags for path variables, insertion failures and interposing; setting an environment variable is not proof that a library loads or an import resolves ([dyld security configuration](https://github.com/apple-oss-distributions/dyld/blob/main/dyld/DyldProcessConfig.cpp)). The experimental SpringBoard hook remains excluded from normal builds after the recorded SIGBUS; its cause is unknown, and it must not be used as a production test route.

## Implementation sequence

1. **Keep the inventory per image.** For each app build, extension and framework, record strong/weak imports, provider ordinal, install name, OS availability and first observed loader failure. Keep static evidence separate from runtime confirmation.
2. **Define the binding mechanism before adding shims.** Prove on owned arm64 iOS fixtures that a supported, app-scoped mechanism can select an alternate provider for a single known missing import while preserving native imports and provider identity. Include a conflicting-provider negative control. Do not infer this from a host debugger test or from `DYLD_INSERT_LIBRARIES` appearing in an environment dictionary.
3. **Implement one complete Swift runtime slice.** Start with static-array metadata plus the generic Foundation bridge path because it is Claude's first recorded unresolved SwiftCore import. The slice must preserve element values, count, Objective-C ownership, copy-on-write, empty arrays and concurrent lazy bridging. Export names alone or a class alias are insufficient.
4. **Validate each additional runtime family independently.** Synchronization needs layout, metadata and working Mutex/Cell/Atomic operations; Observation needs its registered APIs and correct lifetime/actor behavior; framework placeholders must implement behavior actually used. Do not load empty placeholder frameworks into an app as a compatibility claim.
5. **Add API adapters by measured demand.** Prioritize APIs imported by multiple recent apps, then observed runtime calls. Each adapter declares minimum/maximum supported OS, process scope, fallback, known unsupported behavior and a focused regression fixture.
6. **Protect the host process.** Keep launch injection out of SpringBoard until the SIGBUS has a crash report and a reproducer. Test resolver and adapters in disposable owned processes first; use an explicit kill switch, versioned diagnostics and rollback package before any device rollout.
7. **Verify a real launch separately from installation.** The gate is a normal home-screen launch that reaches a usable first screen, followed by core interactions, extensions, background/resume and repeated launches. Record app version, device OS, package hash and logs. A successful build, install or dyld bind is an intermediate result only.

## Current gate

The [arm64 SDK tests](../../tools/research/symbols-abi-probe/README.md#independent-sdk-client) now verify three pieces in explicitly linked clients. The packaged Symbols image supplies all 28 observed names and 59 distinct Symbols imports across the SDK clients. SwiftUI 16 supplies the identity and opacity fallback values. A separate [static storage adapter](../../tools/research/static-array-probe/README.md#explicitly-linked-arm64-clients) supplies the array class metadata and the typed Foundation bridge. Its two layout controls confirm that the original SwiftCore superclass stays in use while link order selects the bridge.

These clients choose their providers at link time. Claude's existing executable still names the system providers. The last observed failure for that executable remains the static storage import. The device tests did not change its bindings or establish that the other missing SwiftUI, UIKit, SwiftCore and Foundation imports are satisfied.

The host bridge experiment is an isolated research control, not a production fix. The early-launch hook is experimental and disabled in normal packages. No code change should claim iOS 18 app compatibility until the binding mechanism and the first missing SwiftCore ABI slice pass owned arm64 device fixtures, and the target app then reaches its entry point without destabilizing SpringBoard.

The 2026-12-12 iPad probe confirmed direct same-install-name provider substitution on an owned fixture, but a proxy that re-exported the extracted iOS 16 `libswiftCore` could not load: its shared-cache segment layout required a 2.45 GB virtual reservation. See the [Claude launch baseline](claude-launch-baseline-2026-12-05.md#live-chained-import-and-core-provider-probe-2026-12-12). The production gate is still unmet.
