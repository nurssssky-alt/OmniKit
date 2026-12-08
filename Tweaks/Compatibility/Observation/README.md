# Experimental Observation backport

The Swift sources are from Swift's `swift-5.9-RELEASE` Observation module, licensed under Apache 2.0 with the Swift Runtime Library Exception; see `LICENSE.txt`. `Locking.swift` adds pthread lock destruction, and `Bridge.c` implements the module's lock and thread-local primitives. The original source hashes and adaptation are recorded in `tools/research/observation-probe`.

This component is experimental and excluded from normal packages. It is not automatically selected for any application. Symbol coverage and fixture behavior do not establish ABI equivalence with every iOS 18 build or SwiftUI integration. Do not enable it for apps until the loader and behavioral gaps are resolved.

`tools/research/observation-probe/test-module-device.sh` builds this module and tests it on iPadOS 16.7.16 using directly inserted copies in owned CLI processes. A basic client built with the iPhoneOS 26.5 SDK passed; an older-runtime client also passed property, timing, nested, throwing, thread-local and concurrent-registration checks. A more complex client built with the newer SDK stopped earlier on a missing `libswiftCore` symbol. These are bounded tests, not evidence that Claude or Sora launches.

`Async/Observations.swift` is adapted from Swift `swift-6.2-RELEASE` and is excluded by default. `OMNIKIT_EXPERIMENTAL_ASYNC_OBSERVATION=1` opts it into this experimental module build; it requires a sufficiently recent iOS SDK and adds a legacy iterator forwarding method with unverified actor semantics. It is not enabled in the normal package. See `tools/research/observations-async-probe/README.md` for test scope and limitations.

The opt-in build uses the Xcode iPhoneOS SDK for this module and a separate Theos object directory. Run `tests/observation/test-build-gate.sh` to verify that switching configurations does not leak async exports into the default build. The full experimental package also requires `OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH=1`; it includes the unverified SpringBoard hook and must not be installed until the incident is resolved.

To build a package containing the experimental compatibility libraries without the SpringBoard hook, use `THEOS=/path/to/theos OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1 make package`. Add `OMNIKIT_EXPERIMENTAL_ASYNC_OBSERVATION=1` to include the newer async API. These are experimental artifacts and do not provide early injection or establish app compatibility.
