# Sora runtime compatibility on iPadOS 16.7.16

## Observed installation and first launch

On iPad6,4 running iPadOS 16.7.16 (20H392), OmniKit 0.0.1-12 allowed only the Sora minimum-OS installer check. The App Store package installed successfully as `com.openai.noface`; the original signed application and FairPlay checks were not modified. At 14:55:31 on 2026-12-05, launchd spawned `NoFace`, and dyld exited with `OS_REASON_DYLD`, code 1: `/System/Library/Frameworks/Symbols.framework/Symbols` could not be loaded. This occurred before normal application execution.

## Mach-O observations

The installed `NoFace.framework/NoFace` arm64 binary has SHA-256 `a0e6218e807dc4cda01f2528f0919ab15b16e4e0716b0e0b8b9726116484a78c`. `otool -l` identifies iOS minimum 18.0, SDK 26.2, and an `LC_LOAD_DYLIB` (required, not weak) for Symbols.framework. Its encryption command has `cryptid 1`; this analysis did not decrypt it or modify it. REA's native Mach-O inspection failed because `dyld_info` rejected an initializer offset; the load-command observations above come from `otool`, not a successful REA inspection.

A read-only Frida probe in the running `appstored` process queried `_dyld_shared_cache_contains_path` and `access(F_OK)` for the framework's required absolute system-library load commands. These five returned neither a shared-cache match nor an accessible file at the requested path:

- `/System/Library/Frameworks/Symbols.framework/Symbols`
- `/usr/lib/swift/libswiftObservation.dylib`
- `/usr/lib/swift/libswift_errno.dylib`
- `/usr/lib/swift/libswift_signal.dylib`
- `/usr/lib/swift/libswift_stdio.dylib`

As a positive control, `DeveloperToolsSupport.framework` was present in the shared cache. The test only covers these direct load commands and the process's filesystem view. It does not establish missing functions in libraries that do exist, later dynamic loads, all app extensions, or whether the absence of an apparently version-specific library is independently fatal after other changes. The first observed dyld failure was Symbols; no successful later launch is claimed.

## Implications for OmniKit

A normal injected tweak runs after dyld has loaded the application's required image graph. The present failure happens before that point, so an ordinary in-app method hook cannot by itself supply the first missing framework. A compatibility experiment would need a separately verified, early-loading library-resolution mechanism and compatible implementations, without modifying the signed app or its security checks. Merely providing empty frameworks is not evidence that the required Swift ABI or application behavior is implemented, and additional missing symbols are likely but unmeasured. No system libraries, app binaries, launch services or signature verification were modified during this analysis.

## Controlled early-loader experiment (2026-12-05)

The reproducible test in `tools/research/early-dyld-probe` builds a signed test command and a small framework whose install name points to a nonexistent `/System/Library/Frameworks/OmniKitProbe.framework/OmniKitProbe`. On the iPad, executing the test as user mobile from `/var/jb/tmp` without an override produced the expected dyld library-not-loaded error. With `DYLD_FRAMEWORK_PATH` set to the test's own directory, dyld loaded the replacement and the program printed `OmniKit probe: 73`. The test script checked both cases and passed. Launching the same test from `/tmp` was killed by the device's existing exec policy; the rootless path worked without changing that policy.

This proves framework path substitution for this jailbreak CLI execution context only. It does not show that SpringBoard supplies or preserves the environment for an App Store app, that a replacement is trusted under Sora's process policy, or that Sora can start. No global launch environment, process security policy, signed app or system library was modified.

`llvm-objdump --macho --bind --lazy-bind --weak-bind` successfully read the installed framework's binding metadata without decrypting its protected content. Grouping by exact library name found 16 distinct Symbols imports, nine Observation imports, four libswift_errno imports, one libswift_signal import, and one libswift_stdio import. The Symbols imports include Swift type metadata, protocol conformance descriptors, and SymbolEffect methods for Wiggle, Replace, Automatic and effect options; the Observation imports include Observable protocol metadata and registrar operations. These are ABI-sensitive, so exporting functions that merely share names would not establish compatibility. The bindings are a static inventory, not evidence that every symbol executes or that there are no other incompatibilities.

## Symbols name-matching fixture

`tools/research/symbols-abi-probe` is an isolated source fixture, not an OmniKit tweak or a working replacement for Apple's framework. A Swift 6.3 compiler targeting iOS 15 with library evolution enabled emitted all 16 recorded Symbols import names. The reproducible `test-build.sh` verifies name presence only; its SDK toolchain also emits an iPhone/MacOSX sysroot warning. The fixture's empty configurations and no-op options do not reproduce the original behavior. Matching linker names does not prove Swift type layout, protocol conformance ABI, interaction with iOS 16 SwiftUI, or correct rendering, and this fixture must not be injected into Sora as a compatibility fix without further work.

## Incremental device experiments

A small UIKit application was registered temporarily in the rootless jailbreak environment. Frida spawned it with `DYLD_FRAMEWORK_PATH` pointing at the controlled test framework; runtime observation confirmed the framework loaded and the application delegate's `didFinishLaunching` was called. Without that environment override, the same app exited. The app was unregistered and its files removed. This establishes behavior under Frida's app-spawn route, not normal home-screen startup.

At 15:16:53, a Frida-spawned Sora run with only the experimental name-matching Symbols fixture advanced past the initial Symbols load error and stopped at missing `/usr/lib/swift/libswiftObservation.dylib`. This is a loader experiment; the incomplete Symbols fixture was not a compatibility fix.

The open Swift 5.9 Observation source was experimentally compiled with a local pthread-based lock/TLS bridge. On iPadOS 16.7.16, an isolated test registered an observation, changed the property, and printed `observation=1, value=42`. All nine Observation imports observed in Sora were exported. The upstream source is from https://github.com/swiftlang/swift/tree/swift-5.9-RELEASE/stdlib/public/Observation/Sources/Observation and remains in temporary storage; its license is Apache 2.0 with Runtime Library Exception. This one test does not establish complete behavior, bridge safety, Swift ABI equivalence or SwiftUI integration. The experimental build is not included in OmniKit.

For errno, signal and stdio, all six Sora-imported Swift symbols were present in the device's existing libswiftDarwin. Three iOS 15-targeted Mach-O re-export libraries were built and tested: all six addresses obtained through the re-exports matched the addresses resolved directly from libswiftDarwin. Sources and the address test are in `tools/research/swift-darwin-reexports` and are not included in the installed package.

At 15:20:57, Sora was spawned with those three re-exports, the experimental Observation build, and the incomplete Symbols fixture. The loader progressed beyond the five missing library names and failed with `OS_REASON_DYLD` code 4: symbol `_$s10Foundation13URLComponentsV6string25encodingInvalidCharactersACSgSSh_SbtcfC` was not found in the device's Foundation. This does not prove that the loaded substitutes are ABI-compatible or that any application functionality ran.

A separate custom Mach-O test simulated a missing symbol in an existing library. On this iPad, the current CLI experiment with `DYLD_INSERT_LIBRARIES` plus `DYLD_FORCE_FLAT_NAMESPACE=1` did not satisfy the two-level reference. That is a bounded negative result, not a proof that no safe compatibility mechanism exists. No signed application files, signature checks, system frameworks, or global launch settings were changed.

A read-only Frida lookup of the iPad's loaded Foundation export table compared 1,373 unique Foundation-namespaced imports from the installed Sora framework. Three names were absent: `URLComponents.init(string:encodingInvalidCharacters:)`, `AttributedString.CharacterView._index(_:offsetBy:)`, and `String.data(using:allowLossyConversion:)`. The first matches the actual dyld error above. This is a per-process export lookup for one image, not a complete compatibility or runtime audit; other libraries, weak imports, ABI differences and dynamic calls remain unverified.

## Foundation wrapper and stronger Observation tests

A controlled wrapper for an ordinary on-disk test dylib successfully exported a new symbol and re-exported an old symbol from the original dylib on the iPad. Its original test file and wrapper were built and signed separately; no existing app was changed. The `tools/research/early-dyld-probe/wrapper/test-device.sh` script checks the new-library control, the expected missing-symbol failure with the old library, and successful wrapper behavior.

The corresponding experiment for an image already in the device's dyld shared cache produced a different result. A test executable linked to a local wrapper around `Foundation.framework` was run with `DYLD_FRAMEWORK_PATH` set to the wrapper. dyld reported that the marker symbol was missing from the original system Foundation (UUID DCE5E587-2A0D-34CF-8245-23E1B12936A9); the local wrapper was not the selected provider in this test. A similar experiment with cached `libcompression` had the same result. `DYLD_SHARED_REGION=avoid` was also tried only in the isolated command, but the process could not load libSystem without the cache. None of these tests altered the cache or the system framework. `tools/research/early-dyld-probe/foundation-wrapper/test-device.sh` reproduces the Foundation observation. These are bounded results on iPadOS 16.7.16, not proof that no other compatible resolver exists.

A temporarily registered, separately built UIKit fixture linked against a missing Foundation marker symbol was spawned under Frida. Frida's attach before resume returned `NotSupportedError: unexpectedly hit a crash ... while initializing suspended process` in dyld; the process exited. The fixture was unregistered and its files removed. This establishes that this particular Frida spawn/attach route did not give a usable pre-resolution hook. It does not characterize every possible debugger or launcher.

The Observation probe now verifies unrelated properties, willSet timing, one-shot notifications, and final values on the iPad. `tools/research/observation-probe/test-device.sh` builds against hash-checked, externally obtained Swift 5.9 sources, checks the nine import names, and runs the test. It does not download, install, or vendor upstream dependencies. Compiler warnings about availability annotations and SDK targeting remain. One process and the tested behavior do not establish ABI equivalence, concurrency safety, behavior under error paths, or production readiness; the pthread bridge does not yet have a validated lifecycle/error-handling design.

A differential URLComponents probe compares the existing iPadOS 16 initializer to newer `encodingInvalidCharacters` modes on the macOS 26 host using the same 2,000 deterministic synthetic strings. The legacy iPad initializer differed from the macOS encoding-enabled result on 344 inputs. A naive strict-mode candidate that accepted only when the legacy round-trip equaled the input differed from the macOS strict result on 37 inputs. macOS 26 is a comparative reference, not a direct iOS 18 oracle; the test does not send requests. In particular, replacing the missing Sora initializer with a direct call to the older initializer would not reproduce the observed newer behavior on this sample. See `tools/research/foundation-url-probe/test-device.sh` for reproduction.

## Scoped system export inventory

A disposable UIKit test process on the iPad loaded each target framework and used `dlsym` on its handle, including re-exports. Comparing those results with distinct direct import names from the installed Sora framework gave the following. A name is marked strong if any recorded binding for that name was non-weak; otherwise it is weak-only.

| Library | Distinct imported names | Unresolved strong names | Unresolved weak-only names |
| --- | ---: | ---: | ---: |
| Foundation | 1,373 | 3 | 0 |
| UIKit | 526 | 168 | 22 |
| SwiftUI | 2,789 | 337 | 150 |
| libswiftCore | 2,113 | 20 | 44 |

The Foundation URLComponents name was also independently observed as a real dyld failure in Sora. The remaining counts are scoped static-import/`dlsym` comparisons, not hundreds of individually observed Sora crashes: dyld resolution, image aliases, re-export behavior, weak availability, exact versions and later runtime execution still require verification. The results nevertheless show that a solution limited to the first Foundation initializer would not address the compatibility surface indicated by the inspected imports. `tools/research/compatibility-inventory/inventory.py` reproduces the lookup for an explicitly selected process and local Mach-O; it can load frameworks into that process and should be used with a disposable test process. The test process and its registered app were removed afterward.

## Cross-library lookup correction

The UIKit count above is specifically the number unresolved through the `UIKit` handle, not a count of implementations absent from the device. A further isolated-process lookup explicitly loaded the system SwiftUI, libswiftFoundation, libswiftUIKit, and libswiftCore images and then searched the global exported-symbol namespace. Of the 168 strong names unresolved through UIKit, 145 were found globally, primarily in `libswiftUIKit.dylib`; 23 were not found in the images loaded for that test. None of the three Foundation, 337 SwiftUI, or 20 libswiftCore strong names unresolved through their respective handles were found by the same global search. These are counts of names and scoped lookups, not separate observed crashes or verified ABI implementations. Global availability does not prove that Sora's two-level UIKit references resolve to the other image, which remains a separate loader problem. The test process and temporary registered app were removed.

A follow-up isolated-process check of `DYLD_SHARED_REGION=private`, `DYLD_USE_CLOSURES=0`, `DYLD_FORCE_FLAT_NAMESPACE=1`, their tested combination, `DYLD_ROOT_PATH`, and `DYLD_IMAGE_SUFFIX` did not make dyld select the local Foundation wrapper; the observed provider remained the cached system Foundation. These environment values applied only to the disposable test command, not to the system or Sora.

The reusable inventory tool now records input SHA-256 and marks failed lookups as incomplete, and its optional global mode explicitly loads the two Swift overlays and SwiftUI in the selected process. The real Sora binary hash and the 145 cross-library strong UIKit-name matches were reproduced through this tool in a disposable process; two additional weak-only UIKit names were also found globally. A controlled binary with one known missing Foundation marker verified that the tool reports the strong import and identifies its hash, and four local unit tests cover strong/weak classification and failure handling. The disposable app was unregistered and its files removed. The main app remains unmodified.

## Further loader and Observation checks

On the isolated Foundation fixture, `DYLD_SHARED_REGION=private`, `DYLD_USE_CLOSURES=0`, `DYLD_FORCE_FLAT_NAMESPACE=1`, `DYLD_ROOT_PATH`, and `DYLD_IMAGE_SUFFIX` did not select the local replacement; the marker still resolved against the cached system Foundation and failed. A higher-version, independently signed Foundation-named test dylib plus `DYLD_VERSIONED_FRAMEWORK_PATH` also failed to resolve the marker, reporting its expected image as `<no uuid> unknown`. The test deliberately contains only a marker and cannot replace Foundation functionality; the result does not establish why dyld reported that provider or exclude other mechanisms. `foundation-wrapper/test-versioned-device.sh` reproduces this experiment on an owned test executable. No global setting or app/system binary was changed.

The local pthread bridge for the research Observation build now checks pthread operation return values and compile-time mutex size/alignment assumptions. The device test adds a throwing mutation, concurrent independent observation scopes, and 128 concurrent registrations against one registrar followed by a single mutation; the run passed. This exercises those scenarios on one device; it is not a proof of memory safety, correct lock lifecycle, compatibility with Apple's binary metadata, or integration into Sora. The research build is still not packaged or installed as part of OmniKit.

## Constructor timing and Observation comparison

An owned test executable was linked against a missing strong symbol, and a separately signed dylib was supplied via `DYLD_INSERT_LIBRARIES`. With the newer test dependency present, the injected dylib's constructor created a marker and the program succeeded. With the older dependency lacking the strong symbol, dyld reported that symbol missing and the constructor marker was absent. `tools/research/early-dyld-probe/symbol/test-constructor-device.sh` reproduces both controls. For this launch path, a normal injected dylib constructor cannot fix the missing symbol because it has not run yet; the result does not cover every possible pre-launch mechanism.

The expanded Observation test now includes nested observation in addition to independent properties, willSet timing, one-shot notifications, error propagation, independent thread-local scopes and concurrent registrations. The same test passed both against the macOS 26 native Observation framework and the experimental Swift 5.9-based build on iPadOS 16.7.16. This comparison covers only those specific cases; the macOS runtime is not an iOS 18 ABI oracle, and the backport is not included in OmniKit.

## RunningBoard launch probe

Read-only runtime inspection found `RBSLaunchContext` exposes an environment property on this device. A separate, locally built mobile-process client requested launch of the temporary OmniKit GUI fixture with only a framework-path environment value set for that target. RunningBoard rejected the request with `RBSServiceErrorDomain` code 1, `Client not authorized`. No application launch through this client was confirmed. No entitlements, authorization checks, system services or global environment were modified to change that result. The test target was unregistered and removed. The isolated fixture and its build instructions are in `tools/research/early-dyld-probe/launcher`; the error is a limitation of this tested client and does not establish that all ordinary application-launch methods are unavailable.

The experimental pthread bridge now destroys initialized mutexes when either Swift observation buffer type is deinitialized. The original, hash-checked upstream source remains unchanged; a guarded build-time transformation creates an adapted temporary copy. The device test used test-only atomic counters across 1,000 observation lifecycles, leaving half of those observations pending, and verified the live mutex count returned to its starting value. The same test suite passed the nested, thrown-mutation, thread-local and concurrent-registration cases. Two local tests check that the source transformation handles both buffer types and rejects unexpected upstream text. This is bounded evidence, not proof of no leaks, Swift ABI equivalence, or readiness for use in Sora. No new dependency or experimental library was installed into OmniKit.

### Independent Swift client through Darwin re-exports (2026-12-05)

The reproducible `tools/research/swift-darwin-reexports/test-client-device.sh` builds a separate Swift client, modifies only its own dependency before signing, and checks its import provider with `dyld_info -imports`. On the iPadOS 16.7.16 device the unchanged client and three variants, each routed through one of `libswift_errno`, `libswift_signal`, and `libswift_stdio`, all ran successfully. The client exercises the `errno` getter/setter and `POSIXErrorCode` initializer/raw value, obtains `SIG_IGN` and `stderr`, and concurrently uses the existing Foundation `URLComponents`. This establishes real calls through these re-exports for the exercised interfaces, beyond the previous matching `dlsym` addresses. It does not establish that untouched App Store binaries can load the libraries, does not implement Sora's missing Foundation initializer, and does not establish the ABI of all exports.

### Device dependency availability across the Sora bundle (2026-12-05)

`tools/research/compatibility-inventory/check_bundle_paths.py` checked the 122 unique absolute dylib paths referenced by the eight Mach-O images in `docs/research/sora-bundle-inventory.json`. In a read-only Frida session attached to `appstored`, it queried `_dyld_shared_cache_contains_path` and `access(F_OK)`; it did not `dlopen` dependencies. 111 paths were represented in the shared cache. Eleven were absent from both the cache and that process's filesystem view:

- Required: `/System/Library/Frameworks/Symbols.framework/Symbols`, `/usr/lib/swift/libswiftObservation.dylib`, and `libswift_errno`, `libswift_signal`, `libswift_stdio` under `/usr/lib/swift`.
- Weak-linked: `libswiftSynchronization`, `libswift_Builtin_float`, `libswift_math`, `libswift_time`, `libswiftsys_time`, and `libswiftunistd` under `/usr/lib/swift`.

This path-level check is not a symbol or behavior test. The complete result with each image reference is in `sora-device-dependency-paths.json`. The three Darwin shims have exercised calls in a separate client; only `libswift_errno` has so far passed the exact missing-install-name, direct-preload test described below. `Symbols` and `Observation` remain experimental/incomplete.

### Direct preloading can satisfy a missing dependency, but current tweak loading is later

Two signed, owned test executables establish an important distinction. A client with a required `LC_LOAD_DYLIB` for the same absent `Symbols.framework/Symbols` path used by Sora failed in the baseline. Supplying a test dylib with that exact install name as a direct entry in `DYLD_INSERT_LIBRARIES` made dyld reuse the preloaded image, bind the marker symbol and launch. A second client had direct missing dependencies on both `Symbols.framework/Symbols` and `/usr/lib/swift/libswift_errno.dylib`. Directly listing both adapters, separated by `:`, resolved both in one process. Its errno call went through the `libswift_errno` re-export to the original system `libswiftDarwin` implementation. The repeatable tests are `tools/research/early-dyld-probe/symbol/test-insert-image-device.sh` and `test-multi-insert-device.sh`.

A negative control matters for the actual tweak architecture: inserting a carrier dylib that itself depends on `libswift_errno` did not satisfy the main executable's direct dependency. The client still failed with `Library not loaded: /usr/lib/swift/libswift_errno.dylib`. This is consistent with the earlier constructor-timing failure: a loaded tweak or one of its dependency images is not automatically an early provider for the app's two-level import graph.

The device reports ElleKit package version 1.2. The inspected upstream ElleKit source snapshot is commit `1017a0d09606ea49ba8bc4d6cccc530d372e640e`; its iOS `posix_spawn` path inserts the ElleKit injector, while the injector later reads per-tweak filters and `dlopen`s matching tweak dylibs ([spawn path](https://github.com/tealbathingsuit/ellekit/blob/1017a0d09606ea49ba8bc4d6cccc530d372e640e/launchd/Implementations.swift#L147-L153), [filter parsing](https://github.com/tealbathingsuit/ellekit/blob/1017a0d09606ea49ba8bc4d6cccc530d372e640e/launchd/Tweak.swift#L16-L31), [later `dlopen`](https://github.com/tealbathingsuit/ellekit/blob/1017a0d09606ea49ba8bc4d6cccc530d372e640e/injector/injector.c#L262-L285)). The exact source-to-installed-binary correspondence has not been independently proven. The current OmniKit `OmniKit.plist` filters only `com.apple.Preferences`, and its ordinary tweak code therefore cannot provide Sora's missing libraries before dyld processes Sora's required dependencies. Theos rootless packaging installs its own libraries under `/var/jb` and uses rootless-aware `@rpath`s ([Theos rootless layout](https://theos.dev/docs/rootless)); this does not create files at Sora's absent absolute `/System/Library` or `/usr/lib/swift` load paths.

```mermaid
flowchart LR
    A[App launch request] --> B[ElleKit pspawn adds injector dylib]
    B --> C[dyld resolves app's required image graph]
    C -->|all dependencies bind| D[Injector constructor runs]
    D --> E[Filter selects OmniKit tweak]
    E --> F[Injector dlopen loads tweak]
    C -->|Symbols missing| G[dyld exits before tweak selection]
    H[Adapters directly listed as DYLD_INSERT_LIBRARIES roots] --> C
```

The controlled tests only set `DYLD_INSERT_LIBRARIES` for an owned executable under `/var/jb/tmp`. They do not prove that the installed jailbreak can pass per-app adapters as direct insert libraries for a normal App Store launch. No launchd setting, jailbreak injector, system service, Sora binary, or signature policy was changed. The remaining launch gate is to establish an authorized per-process pre-dyld route, then load behaviorally valid `Symbols`, `Observation`, and Foundation adapters through it. Ordinary post-dyld Logos/Orion hooks cannot satisfy the first missing strong dependency.

## Explicit adapter and Foundation control

A separately signed owned arm64 client explicitly linked `libOmniKitFoundationProbe.dylib` under its own install name and used the system Foundation in the same process on iPadOS 16.7.16. It called the adapter's marker, round-tripped a Unicode string through UTF-8 data, and parsed an HTTPS URL; all assertions passed. `tools/research/early-dyld-probe/foundation-wrapper/test-explicit-device.sh` reproduces this control. The marker is not a new Foundation API implementation, and this result does not establish ABI equivalence or provide a way to redirect an unchanged App Store binary's Foundation import.
