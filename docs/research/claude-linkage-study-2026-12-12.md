# Claude on iPadOS 16 — what the arm64 clients prove

12 December 2026 · Claude 1.261204.19 (47469503860) · iPadOS 16.7.16 · OmniKit sources at `3cc02e3`

**The current tests do not establish that an already linked application can use the adapters.** Our SDK clients select the experimental libraries at link time. The [recorded Claude executable](claude-load-commands-2026-12-06.md) requires system SwiftCore for the static array class metadata and the three runtime functions listed below with seven reports each. The storage lookup failed in one recorded launch. The other three remain independent candidates. Their failure order is unknown.

This was a host-side study of saved reports and the project's own objects. No device connection, application launch, package installation, or CI run was performed for this study.

## Two different observations

| Evidence | Earliest reported problem | Limit |
| --- | --- | --- |
| [Crash report from 9 December](claude-launch-baseline-2026-12-05.md#device-crash-report-2026-12-09) | dyld code 1, missing `Symbols.framework/Symbols` | Launch gesture and exact environment unknown |
| [Earlier controlled launch with temporary libraries](claude-launch-baseline-2026-12-05.md) | Missing `_$ss20__StaticArrayStorageCN` in `libswiftCore` after several missing images were supplied | Does not establish which failure a new home-screen launch would show |
| [Owned CLI tests](../../tools/research/symbols-abi-probe/README.md#device-evidence-2026-12-12) | Five clients succeeded, including ten runs each with two local packages | Tests used explicitly linked clients, a separate metadata helper and temporary libraries |

The [bundle inventory](claude-bundle-inventory.json) and [import survey](claude-ios16-imports-2026-12-06.json) identify the same main executable by SHA-256. All five images record minimum iOS 18.0 and SDK 27.2. The test objects record minimum iOS 18.0 and SDK 18.5. The SDK field alone does not identify a compiler. Changing the advertised OS or minimum version after linking leaves these recorded dependencies intact.

Of 116 direct dependencies in the main image, 97 are required. The [path survey](claude-ios16-paths.json) could not find six required images and three weak ones. Six of eight experimental libraries in the reviewed package declare the corresponding install names for Symbols, Observation, Synchronization and the errno, stdio and signal Swift libraries. A matching install name does not show that dyld can locate the image in the app launch environment. The two other libraries have distinct OmniKit identities. The extensions have their own dependency lists.

## Why ordinary Swift code adds an early requirement

Apple's [linker documentation](https://github.com/apple-oss-distributions/ld64/blob/main/doc/man/man1/ld-classic.1#L72-L86) and [dyld source](https://github.com/apple-oss-distributions/dyld/blob/dyld-1066.8/dyld/Loader.cpp#L1919-L1932) describe how an ordinary two-level import identifies a dependency as well as a symbol. Resolution includes that image's re-exports. An unrelated image exporting the same name is insufficient. [Required bind targets are resolved before normal initializers](https://developer.apple.com/videos/play/wwdc2022/110362/?time=1523), even when individual memory pages are fixed up later. An import can therefore block launch even if the corresponding UI feature is never used. The public source illustrates the mechanism, without identifying the precise device build of dyld.

Swift 6.1.2's [feature table](https://github.com/swiftlang/swift/blob/swift-6.1.2-RELEASE/include/swift/AST/FeatureAvailability.def#L56-L64) and [runtime-to-OS mapping](https://github.com/swiftlang/swift/blob/swift-6.1.2-RELEASE/include/swift/AST/RuntimeVersions.def#L113-L144) place signed descriptors at Swift 5.9 / iOS 17 and static read-only arrays at Swift 6.0 / iOS 18. [IRGen checks availability](https://github.com/swiftlang/swift/blob/swift-6.1.2-RELEASE/lib/IRGen/IRGenModule.cpp#L2001-L2024) when selecting static storage. An optimized literal can therefore create a strong metadata import without an explicit new API call. [Swift ABI stability](https://www.swift.org/blog/abi-stability-and-more/) lets older binaries run against later compatible runtimes. It does not add later APIs to an earlier runtime. One import entry for this class corresponds to [2,605 recorded locations](../../tools/research/static-array-probe/README.md) in Claude. This count measures neither calls nor distinct APIs.

## Remove one input at a time

Inputs came from [manual run 48984184691](https://github.com/nurssssky-alt/OmniKit/actions/runs/48984184691). The experimental package `0.0.1-1+debug` has SHA-256 `83b744169d5a60e2d15a8c2d66782efa913fbec96de82337dd4bc1dc259a795a`. Compare the digest because other builds share that version. The previously recorded installed version was `0.0.1-34+debug`.

The Linux comparison used the [link check](../../tools/research/symbols-abi-probe/link-sdk-clients.sh) with static arrays enabled, LLD 23.1.5, iOS 16.5 SDK stubs and identical arm64 objects. Each repetition kept the script's platform, explicit libraries, `-ignore_auto_link` and handling of weak `__swift_FORCE_LOAD_` markers unless specified below. These are final-link results, with no attempt to model every Xcode build.

| Change | Result |
| --- | --- |
| Omit `metadata.o`, retain each client's package libraries | 0/5 linked. All five reported only `swift_getTypeByMangledNameInContext2` missing |
| Restore `metadata.o` | 5/5 linked. All contained five helper definitions |
| Repeat both rows with dead code stripping | Same 0/5 and 5/5. Only `swift_getTypeByMangledNameInContext2` survived from the helper in each successful link |
| Omit storage from `combined`, keep the helper | Missing static class metadata |
| Omit the SwiftUI adapter from `combined`, keep the helper | Missing `ContentTransition.symbolEffect` |
| Link Foundation first in `arrays`, keep both libraries | Foundation supplies the forward bridge. Static metadata still comes from OmniKit |

The [helper](../../tools/research/swift-metadata-probe/adapter.c) is linked into the clients. The retained definition forwards the request to the older runtime lookup without the `2` suffix. None of its five entry points appear as direct exports of the eight experimental libraries. Its arm64-only forwarding has a narrow rationale in the [Swift runtime declarations](https://github.com/swiftlang/swift/blob/swift-6.1.2-RELEASE/include/swift/Runtime/RuntimeFunctions.def#L2049-L2072) and [lookup implementation](https://github.com/swiftlang/swift/blob/swift-6.1.2-RELEASE/stdlib/public/runtime/MetadataLookup.cpp#L2451-L2479). This does not demonstrate descriptor compatibility across runtimes or arm64e. An [earlier client linked to system Core](../../tools/research/swift-metadata-probe/README.md) still failed when a separate helper image was present.

### What would count as progress

Adding exports to a library that dyld cannot locate will not resolve a missing-image error. All 16 recorded names are already present in the test package. The next useful evidence for this stage is a successful library lookup under the launch conditions being evaluated.

For the second failure, the missing metadata is a data reference. A function that runs after normal startup cannot satisfy an earlier unresolved data reference. The current package has no demonstrated way to make the existing system-bound reference use the tested metadata while preserving native SwiftCore behavior. A build from source targeting an older OS can change the emitted requirements. The existing binary cannot obtain that benefit from an updated version string.

## How much of the survey is exercised

| Selected provider | Names checked | Unresolved strong | Unresolved weak only |
| --- | ---: | ---: | ---: |
| SwiftUI | 3,333 | 627 | 174 |
| UIKit | 595 | 186 | 28 |
| Foundation | 1,681 | 32 | 0 |
| libswiftCore | 1,820 | 36 | 4 |
| Total | 7,429 | 881 | 206 |

The [survey](../../tools/research/compatibility-inventory/inventory.py) queried library handles in another process. Claude's report recorded no explicit overlay preload. [Handle lookup and static binding search different dependency sets](https://github.com/apple-oss-distributions/dyld/blob/dyld-1066.8/dyld/Loader.cpp#L2226-L2252). Treat these as candidates for investigation. The survey excludes Symbols itself and the other five missing images.

A separate export check found all [16 main executable names](../../tools/research/symbols-abi-probe/claude.txt) and all [21 widget names](../../tools/research/symbols-abi-probe/claude-widget.txt) in the packaged Symbols library. The main set is contained in the widget set. The five SDK objects reference 59 distinct Symbols names overall. These are independent of the four-provider totals above.

- After removing one Mach-O underscore, the union of undefined names in the five SDK objects intersects the 881-name set at **three** names. These are the static storage metadata, the metadata lookup helper and the SwiftUI transition. Only the first and last have direct address exports in the eight packaged adapters. Re-exports were excluded. These intersections measure the scope of the tests, with no inference about how many APIs remain.
- Of 186 UIKit candidates, **107** match names in `libswiftUIKit.dylib` in the arm64 iOS 16.5 SDK. Checked 581 TAPI v3/v4 files under `System/Library/Frameworks` and `usr/lib`. An owned Swift 5.8 control linked `IndexPath.row` and `IndexPath(item:section:)` there and type metadata to Foundation. The [LiliTe report](lilite-ios16-imports-2026-12-05.json) found 24 of those names in that overlay on device. None of this proves resolution for Claude's UIKit imports.
- With Linux LLVM 23.1.5, the legacy bind, weak and lazy tables showed **zero** rows for each new client. `llvm-objdump --macho --dyld-info` showed 50, 71, 84, 59 and 110 bind locations for arrays, stress, effects, transition and combined. Verify [chained imports](https://github.com/apple-oss-distributions/dyld/blob/dyld-1066.8/common/MachOAnalyzer.cpp#L4348-L4359), location counts and undefined symbols separately. This control does not invalidate the historical Xcode output.
- Among 627 SwiftUI candidates, 305 demangled names match ten prefixes. These include 78 type metadata names, 70 opaque type names, 57 nominal type descriptors, 47 conformance descriptors and 53 other descriptor or witness names. Some are accessors. One API can require several of these names.

## Recurring Core names

The nine top-level `*-ios16-imports-*.json` reports contain 36 distinct unresolved strong Core names in total. All 36 occur in Claude. Grouping by demangled name gives 13 RangeSet, 12 AnyObject array specializations, seven runtime functions, two Never Codable witness tables, one String validation function and one static storage metadata object.

| Core name or operation | Reports with the same unresolved strong name |
| --- | ---: |
| `swift_getTypeByMangledNameInContext2` | 7 |
| `swift_getTypeByMangledNameInContextInMetadataState2` | 7 |
| `swift_getOpaqueTypeConformance2` | 7 |
| `Array._makeUniqueAndReserveCapacityIfNotUnique` for AnyObject | 7 |
| `Array._createNewBuffer` for AnyObject | 7 |
| `Array._appendElementAssumeUniqueAndCapacity` for AnyObject | 7 |
| `_ArrayBuffer._getElementSlowPath` for AnyObject | 7 |
| `__StaticArrayStorage` | 2 |

The four array operations do not all occur in the same seven apps. Count each report once per exact provider and symbol. The reports differ in overlay setup and form a convenience sample.

## What to validate next

1. **Keep the provider comparison as the first gate.** In owned arm64 clients, record the final provider and every compiled-in helper. Compare a system-bound control with an explicitly linked control and preserve the missing-dependency case. A passing explicitly linked client cannot close the system-bound failure. For source builds, compare identical optimized code targeting iOS 16, 17 and 18 under one SDK. Use [availability checks](https://developer.apple.com/documentation/xcode/running-code-on-a-specific-version) for newer APIs. [Function back deployment](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0376-function-back-deployment.md#detailed-design) operates at build time and has limited scope.
2. **Check the real bridge shapes.** The current SDK stress client uses the force bridge. Claude's main imports the conditional and unconditional reverse bridges. The inspected 16.5 SDK already declares those names. This is a question of behavior if reached. The [earlier isolated comparisons](../../tools/research/array-specialization-probe/README.md) cover selected cases of both. The experimental slow path incorrectly accepted an NSNumber where NSString was required. Both [Swift 5.8](https://github.com/swiftlang/swift/blob/swift-5.8-RELEASE/stdlib/public/core/ArrayBuffer.swift#L466-L511) and [6.1.2](https://github.com/swiftlang/swift/blob/swift-6.1.2-RELEASE/stdlib/public/core/ArrayBuffer.swift#L466-L511) check the requested element type. Keep this failure as a negative control. The [forward adapter](../../Tweaks/Compatibility/SwiftCore/ArrayFoundationBridge.swift) copies static elements in O(n) time and space, unlike the [native deferred bridge](https://github.com/swiftlang/swift/blob/swift-6.1.2-RELEASE/stdlib/public/core/SwiftNativeNSArray.swift#L405-L427).
3. **Prioritize recurring cases after the binding gate.** Along with the Core names above, the two-value [SwiftUI onChange overload](https://developer.apple.com/documentation/SwiftUI/View/onChange%28of%3Ainitial%3A_%3A%29-4psgg) and its opaque result descriptor occurred together in seven reports. Include initial delivery and subsequent changes when comparing observable behavior.
4. **Keep launch and functionality separate.** A new controlled app launch would need its own evidence of reaching the entry point, a usable screen and subsequent interactions. No change to the installed app, device configuration or system runtime was made.

The previous [shared-cache experiment](claude-launch-baseline-2026-12-05.md#live-chained-import-and-core-provider-probe-2026-12-12) failed while reserving about 2.295 GiB of virtual address space. [Mach error 3](https://github.com/apple-oss-distributions/xnu/blob/main/osfmk/mach/kern_return.h#L80-L96) and the [cache layout](https://github.com/apple-oss-distributions/dyld/blob/main/doc/CacheLayout.md#building-a-shared-cache) do not establish physical RAM exhaustion. The experiment provides no evidence that a second Swift runtime would preserve type identity or ownership.
