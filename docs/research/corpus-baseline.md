# Compatibility corpus baseline

Device inventory collected read-only using `ideviceinstaller list --user` on 2026-12-05. These entries are candidates for analysis, not a 12-build iOS 18 corpus. An installed older release is not evidence about the compatibility of its newer release. No app, app data, account metadata, or installation was changed.

| Identifier | Version / build | App min OS | Main SDK | Mach-O images | Main executable SHA-256 (prefix) | Main-image linked families |
| --- | --- | --- | --- | ---: | --- | --- |
| app.swiftgram.ios | 13.2 / 361 | 15.0 | 27.1 | 7 | `de58ffd6d970df69…` | UIKit, WebKit, media, Telegram frameworks |
| com.google.Gmail | 6.0.250825 / 6.0.250825.1799652 | 16.0 | 18.4 | 7 | `1fed6d15d795728a…` | SwiftUI, UIKit, WebKit, media |
| com.openai.chat | 1.2024.348 / 12643679358 | 16.4 | 18.1 | 4 | `b1ac6a063ef7006d…` | SwiftUI |
| ru.kinopoisk | 8.28.1 / 171129 | 16.4 | 18.5 | 4 | `7c3f305be985401e…` | SwiftUI, UIKit, WebKit, media, vendor frameworks |
| su.ffg.happ | 6.5.0 / 2611270926 | 15.0 | 27.0 | 2 | `e43c6f173c8db217…` | SwiftUI, UIKit, WebKit, media, vendor frameworks |
| com.google.gemini | 1.2026.1870010 / 1.2026.1870010.0 | 16.0 | 26.2 | 5 | `172008e0a56b4c5e…` | Gemini control; SwiftUI, UIKit, WebKit, media |
| com.openai.noface | 1.2026.076 / 1773776537 | 18.0 | 26.2 | 8 | `1400947a1c2808f9…` | Sora control; SwiftUI, UIKit |

The machine-readable [installed-app corpus report](installed-app-corpus-2026-12-05.json) records full executable hashes, architectures, SDK/minimum OS per image, extensions, and linked dependencies. Its seven builds comprise five baseline candidates and two separate controls. Main-image load commands cover four candidate builds linked to SwiftUI, four to UIKit, and at least four to WebKit, media, or vendor frameworks; these flags indicate linked dependencies, not API use or runtime execution. Nested image SDK and minimum-OS metadata may differ from the main app.

## Additional iOS 18 control: Xonora (2026-12-07)

The publisher's unsigned [Xonora 1.0.8 release](https://github.com/hayupadhyaya/xonora-ios/releases/tag/v1.0.8) provides a second public iOS 18 target. The downloaded IPA matched its GitHub release SHA-256 `fb75f7a270f96d5e6476bd919da4f915992b77260570b5b3fc80e2bc40a74722`. The bundle identifies `com.ma.xonora`, build 1, declares iOS 18.0, and includes iPhone and iPad device families; its main executable reports iOS 18.0 and SDK 26.5. The [bundle inventory](xonora-bundle-inventory-2026-12-07.json) includes the iOS app, extension, frameworks and watch app. The unsigned IPA was inspected locally, not modified, signed, installed or launched.

A read-only [path check](xonora-ios16-paths-2026-12-07.json) in a disposable process on iPadOS 16.7.16 found the main image strongly requires missing `Symbols` and `libswiftObservation` libraries; `libswift_Builtin_float` is weak-linked. A separate [main-image lookup](xonora-ios16-imports-2026-12-07.json) found 1 Foundation, 48 SwiftUI and 15 libswiftCore strong names unresolved through their specified library handles; no UIKit strong names were unresolved. These are scoped `dlsym` comparisons, not observed launch failures or complete nested-image coverage.

The experimental Observation adapter exports all eight names imported from `libswiftObservation` by Xonora's main executable ([comparison](xonora-observation-coverage-2026-12-07.json)). The initial Symbols fixture lacked four of the app's seven imported names ([original comparison](xonora-symbols-coverage-2026-12-07.json)); after adding a variable-color value model, it exports all seven ([updated comparison](xonora-symbols-coverage-variable-color-2026-12-07.json)). The model has limited differential value-semantics tests, not rendering or SwiftUI integration. Name coverage alone does not establish dyld binding, ABI compatibility, SwiftUI behavior, or a working app. The other missing libraries and system-framework symbols remain unresolved.

## Public-release candidate corpus (2026-12-05)

Seven additional app builds were acquired from their publishers' public GitHub Releases. Each IPA SHA-256 matched the release asset digest; binaries were not modified, signed, installed, or executed. The complete [public-release manifest](public-release-ipa-corpus-2026-12-05.json) and per-build static inventories in `public-ipa-inventory/` record source, version/build, full hashes, every Mach-O image, architectures, per-image SDK/minimum OS, and linked dylibs.

| App | Version / build | App min OS | Main SDK | Mach-O images | Main-image SHA-256 prefix |
| --- | --- | --- | --- | ---: | --- |
| Sheaf | 1.7.1 / 265 | 17.6 | 26.2 | 5 | `855f7c2b6452…` |
| Cobalt | 0.1.0 / 1 | 17.0 | 26.2 | 3 | `22e8ab1c4bb5…` |
| Metrolist | 14.1.0 / 14.1.0 | 15.0 | 26.5 | 3 | `a0b8981470bf…` |
| LiLite | 1.0.63 / 88 | 17.0 | 27.1 | 1 | `464e3dd788ed…` |
| KidPad | 2.0.0 / 2 | 17.0 | 26.5 | 1 | `9bf6d7c69333…` |
| ForgeSign | 2.8.9 / 40 | 16.0 | 26.5 | 3 | `3afe6b2206ef…` |
| Sift | 1.3.0 / 4 | 17.0 | 26.0 | 1 | `9bac081db721…` |

These seven plus the five installed baseline candidates complete the 12-candidate static corpus; Sora and the older installed Gemini remain separate controls. Across these 12 bundles, static load commands link SwiftUI in 12, UIKit in 12, and WebKit/media/vendor families in 9. These counts are only framework-link evidence. They do not prove which APIs are called, whether a framework is weak-linked, or whether any app launches on iPadOS 16.

Two image-level anomalies need follow-up rather than assumptions: Sheaf's notification extension reports minimum iOS 26.4 while its app and widget report 17.6; Metrolist's Sentry framework reports minimum iOS 100.0 while its main app reports 15.0. The existing Gemini 18.2 catalog build is still not acquired, so the corpus still lacks a second App Store app build with a verified iOS 18 minimum. Sora remains the only such control presently analyzed.

## Sora bundle inventory (2026-12-05)

A read-only copy of the installed, still-protected Sora bundle was inventoried without decryption or execution. [Machine-readable metadata](sora-bundle-inventory.json) records eight Mach-O files: the main executable, five framework images, a bundled Swift dylib, and one notification extension. The main executable and extension report minimum iOS 18.0 / SDK 26.2. The NoFace framework reports 119 direct linked-library load commands and was read using `otool` because `dyld_info` rejected an initializer offset; this fallback is a load-command observation and does not establish that the image is valid or runnable. Weak-linked dylibs are marked separately. The `Sentry` image reports minimum OS 100.0 in its Mach-O metadata; its practical interpretation and runtime impact have not been established. This is still one iOS 18 app build, not a 12-build corpus; imports and device availability for every nested image remain to be checked.

## Selected main-image symbol lookup on iPadOS 16.7.16

The seven public-release main executables were compared against Foundation, UIKit, SwiftUI, and libswiftCore in a running App Store process on the device. Reports are named `<app>-ios16-imports-2026-12-05.json`. Counts below are strong imported names not found by `dlsym` in their specified library; weak imports are recorded separately in the reports. This does not cover every library, nested image, actual dyld binding, or behavior. The process also preloaded SwiftUI and selected Swift overlays for a separate global lookup.

| Build | Foundation | UIKit | SwiftUI | libswiftCore |
| --- | ---: | ---: | ---: | ---: |
| Cobalt | 0 | 0 | 4 | 12 |
| Metrolist | 0 | 0 | 0 | 0 |
| LiLite | 1 | 65 | 229 | 16 |
| Sheaf | 0 | 0 | 28 | 7 |
| KidPad | 0 | 0 | 19 | 13 |
| ForgeSign | 0 | 0 | 0 | 0 |
| Sift | 0 | 0 | 35 | 11 |

Across five of these seven main executables, the missing set includes SwiftUI `onChange(of:initial:_:)` and its opaque type descriptor, as well as `swift_getOpaqueTypeConformance2`, `swift_getTypeByMangledNameInContext2`, and `swift_getTypeByMangledNameInContextInMetadataState2`. These are candidates for investigation, not verified implementations or proof of the first launch failure. For LiLite, 36 of the 65 UIKit names unresolved in the named library appeared somewhere in the loaded global namespace; their actual bindings and behavior remain unverified. These counts describe 7 of the 12 candidate builds and do not establish coverage across the full corpus.

Adding the separate installed Claude build to these seven reports produces eight reports, with six sharing the two `onChange(of:initial:_:)` names and three metadata runtime entry points. Six also share four AnyObject-specialized Array names. Sixteen SwiftUI names and eleven libswiftCore names occur in at least five reports. Reproduce the ranking with `python3 tools/research/compatibility-inventory/rank_missing_symbols.py docs/research/*-ios16-imports-2026-12-05.json docs/research/claude-ios16-imports-2026-12-06.json`. This ranks unresolved names in selected lookups, not confirmed launch blockers, and Claude is not part of the original 12-candidate acceptance corpus.

## Absolute system dependency paths on the device

The seven public-release inventories were checked against the iPad's shared cache and filesystem. The main images of LiLite and Sift both require the absent `Symbols.framework`; LiLite also requires the absent `libswiftObservation.dylib`. Sheaf's notification extension has a weak reference to the absent `libswift_Builtin_float.dylib`. Reports are in `public-ios16-paths/`. The remaining public builds had no absolute path classified absent by this method. `@rpath` resolution, actual dyld binding, and behavior were not established. The existing Symbols prototype is a Sora-specific name fixture; its coverage and ABI for LiLite and Sift are unknown.

Selected library lookups were also run for five nested iOS images, with results in `nested-ios16-imports/`. Metrolist's widget, for example, has seven SwiftUI and three libswiftCore strong names unresolved by this lookup even though its main image had none in the four checked libraries. OpenSSL, NodeMobile and Sentry yielded no recognized imports from those selected libraries; their other dependencies were not checked by the symbol tool. Watch images were excluded from the iPad symbol comparison.

## Symbols fixture name coverage

Static bind-table comparison with `tools/research/symbols-abi-probe/expected-symbols.txt` shows Sift imports 9 distinct names from Symbols, of which 6 appear in the Sora fixture's expected names. Its other 3 are `BounceSymbolEffect` constructor, metadata accessor, and conformance descriptor. LiLite imports 17 distinct Symbols names, 6 in that expected list; its other 11 include Bounce, Pulse, VariableColor and repeating options. These are name comparisons only, including weak binds where present. They do not prove exported ABI or behavior, and the Sora fixture was not expanded or packaged.

LiLite's main image imports nine distinct names from `libswiftObservation`; all nine are present in the Sora expected-name list. A local `nm` check of the existing experimental build found all nine exports. This is name-level coverage only: the build has not been linked or exercised by LiLite, and ABI equivalence and SwiftUI integration remain unverified.
