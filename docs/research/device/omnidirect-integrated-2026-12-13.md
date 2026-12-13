# OmniDirect in-process checks — 2026-12-13 UTC

Device: iPad6,4, iPadOS 16.7.16. Local extended build on d750a62 plus uncommitted Direct changes. Inputs: arrays.o and stress.o (iOS SDK 18.5, minimum 18.0) and adapter package from CI 48991536736. UIKit host minimum 16.0. Linker warned about the newer object minimums. Only the test executable was updated; the two additional libraries were placed in the private Direct test directory. No package installation.

## Device log (sanitized)

Cold launches via `uiopen --bundleid com.nurssssky.omnikit.direct`, terminating only OmniDirect between runs. Prior result `PASS pid=52046` moved aside. Each row gives launch time, independently observed process PID and fresh result file contents.

```text
16:28:26  52847  PASS pid=52847 clients=arrays,stress
16:28:44  52865  PASS pid=52865 clients=arrays,stress
16:28:49  52883  PASS pid=52883 clients=arrays,stress
SpringBoard PID before/after: 36655 / 36655
OmniDirect reports in mobile CrashReporter before/after: 0 / 0
```

## Interpretation

`OmniKitDirectCheck` verified 27 variable-color combinations and automatic, replace and magic transition values (not rendered animation). The executable contains direct calls to `_ODarrays` and `_ODstress`. The SDK clients returned after checking literal arrays, string and integer NSArray access, 128 concurrentPerform iterations per launch, copies, slices, reverse bridges including nil and mixed-type rejection, and weak-reference release. Results are aggregate, not individual traces. The executable calls `swift_getTypeByMangledNameInContext2` via the metadata adapter; successful execution is indirect evidence, not a standalone check of all metadata or opaque types. No manual icon tap or third-party app tested.

## Confirmed scope and exclusions

Only the explicitly linked arm64 test host and the two named SDK clients were exercised. Swift Metadata coverage is partial: the lookup import and call site were verified statically, but no per-call runtime trace or independent metadata identity check was collected. There was **no isolated opaque-type test** in this run. The 384 loop iterations do not establish simultaneous thread count or prove race freedom. Reopening an existing PID does not repeat the dispatch-once checks. These results do not imply automatic compatibility for previously built apps.

## Reproduction

Follow the [Direct build instructions](../../../tools/research/symbols-abi-probe/direct/README.md) with the Direct dylib below, the CI package and SDK objects. Host clang/LLD 23.1.5, Theos iPhoneOS16.5.sdk directory. Two independent output directories compared byte-for-byte equal (`diff -qr`); both executables matched the device hash. This reproduces the app from saved inputs, not the upstream SDK compilation.

```text
cd6a97cc7f159a764b3cbdfb22ed0e12a42d025ff4bed2872e724fac4662e037  arrays.o
ab16016723f17df0e3b95e3bbe5b1a2eecafc7752eb0a16d11ccb850a8742dd6  stress.o
d5fbe851d82dbbab8be830f92b72446c31d6e5e4716b465e569752e88d1f7f7f  compatibility-libraries.deb (CI 48991536736)
```
## Device SHA-256 after runs

```text
b3d0f305465760cf9a217357645f9a0a6bd973af3056f8a83f3cfae8d44783ea  OmniDirect
755f452de53db7be54946428dda1e2a06ba0af56e7a0225bc74f42925c7e6806  libOmniKitStaticArrays.dylib
8bb3485783b8bcb6d4b0787fd9383451d4922cc0ae38136d6dded64ed0a30db1  libOmniKitSwiftMetadata.dylib
d415be1683f09e050813027e4a92f0904f1168ac72a2ee16d7e14e9a30ba5901  Direct/OmniKit.dylib
a32fbee2f09361525f0e516e41d3c15df04ee8a8f34cb0c68c278604b110837f  installed tweak (same before and after)
```
