# OmniKit roadmap (394 items)

Working checklist for the long-running plan agreed with the operator. Each
section maps to the stages of that plan; a section is only ticked when the
evidence exists in the repository. Research results stay in
`docs/research/`, device results in `docs/research/device/`, and this file
only tracks progress. Update it in the same commit as the work it records.

## 0. Baseline and freeze

- [x] Local `main` at `feb8937`, clean, pushed to `origin/main`.
- [x] `onChange` comparator now compares delivery render offsets; a provider
  delivering the right pairs in the wrong render pass is rejected.
- [x] `packages/onchange-*` traces re-checked against the frozen Apple
  baseline with the stricter comparator.
- [x] Adapter catalog refreshed against current module contents (`docs/research/adapter-catalog.json`, commit 61f4f91).
- [x] Reader-facing index updated with the current device results.

## 1. Claude incompatibility map

- [x] Bundle inventory, import survey and path survey exist under
  `docs/research/claude-*`, recorded for build `47469503860`.
- [x] One consolidated machine-readable registry (`docs/research/claude-requirements.json`,
  built by `tools/research/claude-requirements/build-registry.py`, tested by
  `test_registry.py`): image, required/weak, iOS 16 availability, OmniKit
  owner, evidence stage.
- [x] Registry distinguishes `missing_image`, `binding_target`, `unclassified`
  and `research_candidate`: 11 Array/ContiguousArray strong symbols already
  have a probe implementation in `tools/research/array-specialization-probe/`,
  recorded as candidates, not as packaged compatibility.

## 2. iOS 16/17/18 comparison

- [x] One source, three deployment targets: iOS 16 ran on device, iOS 17 and
  18 stopped on `swift_getTypeByMangledNameInContext2`.
- [x] `swift_getTypeByMangledNameInContext` → `...InContext2` at 16→17 and
  `__StaticArrayStorage` / `__swiftImmortalRefCount` at 17→18 recorded.
- [x] Optimized vs `-Onone` comparison for the same client under Swift 5.8: identical imports (`tools/research/deployment-matrix/`).
- [x] Xcode Swift 18.5 matrix (manual CI run 49873075379, `deployment_matrix=true`, success) for the same source at iOS 16/17/18 × `-Onone`/`-O`:
  - `-Onone`: iOS 16 uses `...InContextInMetadataState`; iOS 17 and 18 use `...InContextInMetadataState2`;
  - `-O`: iOS 16 uses `...InContext` and `swift_initStaticObject`; iOS 17 uses `...InContext2` and `swift_initStaticObject`; iOS 18 adds `_$ss20__StaticArrayStorageCN` and `__swiftImmortalRefCount` and drops `swift_initStaticObject`; all optimized builds reference `_$ss23_ContiguousArrayStorageCMn`.
  - Artifact `deployment-matrix` of that run was downloaded and inspected with `llvm-nm -u`; `summary.json` written by the script is empty (`configs: []`) because the summary was built incorrectly — the table and objects are authoritative.

## 3. Binding architecture (P0 gate)

- [x] Provider selection must be proven on owned fixtures; equals
  `tools/research/swift-metadata-probe/test-system-bind-device.sh`, which
  fails with a system-bound import even with the adapter inserted.
- [x] `OmniLink` fixture matrix A–E, plus G, executed on iPadOS 16.7.16
  (`tools/research/binding-gate/README.md`, commit 410246c): A fails with
  `missing symbol called`; B passes; E fails the lookup comparison; C, D and G
  fail, so no runtime override redirects an import naming
  `/usr/lib/swift/libswiftCore.dylib`.
- [x] Decision record: **blocked for already-linked third-party binaries.** The
  only demonstrated route is a client linked against the OmniKit provider (B);
  automatic redirection of system-bound imports is recorded as a platform
  limitation, not as a pending implementation. Claude tests (sections 23-25)
  therefore remain blocked.
- [x] Last variant closed: an insert image named `/usr/lib/swift/libswiftCore.dylib`
  exporting only our six symbols makes dyld require the whole SwiftCore surface
  from it and fails on `_$sBOWV` (`tools/research/core-insert-probe/`,
  commit d2c3163). A complete replacement would need the full ABI surface,
  which the earlier ~2.3 GiB shared-cache test showed is not loadable here.

- [x] `SwiftCore.Array` AnyObject family (12 `_Ts5` symbols): Swift 5.8
  library `tools/research/array-specialization-58/libOmniKitArraySpec58.dylib`
  (bodies from the SDK interface, 12 exports) passes a device binding test on
  iPadOS 16.7.16 (`PASS: Array AnyObject specializations behave`, 12 `_Ts5`
  bindings all to the library). Limitation: Swift 5.8/SDK 16.5 does not emit
  `_Ts5` imports from normal source; the client names them explicitly.
  `swift_getOpaqueTypeConformance2` conditional conformance and second protocol
  verified on device (commit e6915a3). 64-bit opaque index forwarding verified
  on device (commit fcc6bdf). Research candidate, not packaged.
- [x] `SwiftCore.Never` family (2 witness tables `Never: Encodable` /
  `Never: Decodable`): `tools/research/never-codable-probe/` builds
  `libOmniKitNeverCodable.dylib` by compiling the conformances inside module
  `Swift` with Swift 5.8; a client with a `Never?` Codable payload and direct
  `Never` generic instantiation emits both witness imports and they bind to
  the library on iPadOS 16.7.16 (`PASS: Never Codable witnesses behave`).
  The compiler emits these imports only when the conformance is declared in
- [x] `SwiftCore.RuntimeFunctions` family (`swift_getExtendedFunctionTypeMetadata`,
  `swift_willThrowTypedImpl`, Swift 6 typed throws): `tools/research/runtime-functions-probe/`
  provides both on iOS 16.7.16 — extended metadata forwards to the iOS 16
  metadata builders; the typed-throw hook mirrors Swift 6 `ErrorObjectCommon.cpp`
  (handler pointer, fallback boxes via `swift_allocError` and calls `_swift_willThrow`).
  Device: 4/4 PASS, both imports bind to `libOmniKitRuntimeFunctions.dylib`.
  Limits: `extendedFlags`/`thrownError` ignored; iOS 16 global-actor metadata is
  not idempotent; Swift 5.8 cannot emit typed-throw syntax, so the client declares
  the symbols explicitly. Research candidate, not packaged.
- [x] `SwiftCore.RangeSet` (13 symbols) measured on iPadOS 16.7.16: system
  `libswiftCore.dylib` dlopen + dlsym finds 0/13; the iPhoneOS 16.5 SDK
  `Swift.swiftinterface` does not declare the type. `Swift.RangeSet` is a
  Swift 6 stdlib type; recorded in `tools/research/rangeset-probe/README.md`
  as not implemented (would need a reconstructed type, nested collection and
  conformance descriptors the 5.8 compiler cannot emit; appears only in Claude).
- [x] `Foundation.Format` family (24 strong imports) checked against the
  iPhoneOS 16.5 SDK: 0 declared, 0 in `libswiftFoundation.tbd`; the SDK has
  no full Foundation interface. `DiscreteFormatStyle`/`AnchoredRelativeFormatStyle`
  are Swift Foundation 5.9 (iOS 17+) types; recorded in
  `tools/research/foundation-format-probe/README.md` as research only.
- [x] UIKit strong requirements re-classified against the 16.5 SDK stubs:
  107 of 186 are exported by `libswiftUIKit.dylib` (an overlay), not by
  `UIKit` itself — recorded as `binding_target` with `provider_hint`, not
  as missing API (builder now reads `--sdk`/`OMNIKIT_SDK`). 79 remain
  unclassified, mostly iOS 17 trait API. Whether Claude resolves them to
  the overlay is a loader question; a device-side check of the 107 is next.
  module `Swift`. Research candidate, not packaged.
- [x] Device lookup of the 107 binding_target names in `libswiftUIKit.dylib`
  on iPadOS 16.7.16: **107/107 found** (`tools/research/uikit-overlay-lookup/`).
  They exist at runtime; the remaining question is whether a two-level UIKit
  import resolves to the overlay (loader problem, not missing API).

## 4-21. Adapters, tests, tooling

Tracked per module in each `Tweaks/Compatibility/<Module>/README.md` and
`tools/research/<probe>/README.md`; the roadmap does not duplicate them.

- UIKit traits family (`UIMutableTraits` / `UITraitDefinition` /
  `UITraitOverrides` / `UITrait*`): iOS 17+ API, absent from the iPhoneOS
  16.5 SDK; tracked as research only in
  `tools/research/uikit-traits-probe/README.md`.

## 22. Agents

- [x] All roles pinned to `апиндекс/DeepSeek V4.1 Flash`; V4 Pro removed from
  `subagents.agentOverrides` and from `modelScope.allow`.

## 23-25. Claude trials, release

Blocked until section 3 has a decision. No Claude launch, package install or
device configuration change is performed as part of roadmap throughput.

## Breakthrough: ordinal patch and identity carriers (2026-12-19)

- [x] **Import-ordinal patch in a suspended process** (`tools/research/ordinal-patch-probe/`):
  while the target is suspended (`POSIX_SPAWN_START_SUSPENDED`, root helper with
  `task_for_pid-allow`), the low byte of a chained-fixup import entry can be
  rewritten. On an owned client, patching `_$ss20__StaticArrayStorageCN` from
  libswiftCore (ordinal 1) to the provider's own dependency ordinal (4) binds it
  to the packaged static-arrays library.
- [x] On Claude, ordinals above its 116-dependency table are rejected
  (`unknown library ordinal`), but an ordinal naming an inserted image that
  carries that dependency's install name binds to the inserted image. Patched
  ordinal 100 (libswiftObservation, replaced by the packaged Observation) plus
  a research-only Observation identity carrier exporting the static-array alias
  got Claude **past** `_$ss20__StaticArrayStorageCN` to the next missing symbol
  `_$s7SwiftUI23CoordinateSpaceProtocolMp` (crash 212552).
- [x] **Identity carriers**: inserting a dylib with SwiftUI's own install name
  (re-exporting the SDK SwiftUI stub plus one extra stub export) redirects
  Claude's SwiftUI imports to the carrier **without any ordinal patch**; the
  next miss becomes `_$s7SwiftUI4ViewMp` expected in the carrier image
  (`tools/research/ordinal-patch-probe/swiftui-carrier/`, crashes 213730/213806).
- Meaning: the remaining gap to a Claude launch is the **content** of the
  identity carriers (the 627 SwiftUI strong symbols etc.), not the loader
  mechanism. Next: implement carrier libraries that export the missing
  names (SwiftUI, UIKit, Foundation) and populate the static-array alias.
- Limits: `spawnpatch` is a root helper using `task_for_pid`; not a home-screen
  launch path. All runs are `Claude-*.ips.forced-by-frida` reports. Claude
  still crashes before its entry point.

## 2026-12-20: after the objc-classes fix

- [x] `auto-carriers.py` now reads TAPI `objc-classes:` and `weak-symbols:`;
  ObjC classes were wrongly stubbed as zeros (522 symbols); corrected missing
  counts (UIKit 186, Network 54, libc++ 43, HealthKit 39, ...; 0 for most
  frameworks). Remaining truly missing ObjC classes get empty root classes.
- [x] With 39 path-patched carriers + 9 inserted adapters dyld binds all 56
  images and Claude reaches Objective-C image mapping; crash is now SIGBUS
  (KERN_PROTECTION_FAILURE) on a Claude __DATA_CONST write inside
  `libobjc map_images_nolock` (`Claude-2026-12-20-084525`), not a missing
  symbol. Open cause; next step is bisecting the carrier set / the ObjC
  root-class stubs.
- [x] LC_LOAD_DYLIB capacity: `libSystem.B.dylib` and `libc++.1.dylib` entries
  are too short for `/var/jb/tmp/np/lib...dylib` carrier names; use
  `/var/jb/tmp/sys.dylib` and `/var/jb/tmp/c.dylib`.

## 2026-12-20: new experimental package installed on device

- Built the full experimental compatibility package locally with Theos
  (`THEOS=~/.cache/omnikit-theos`, `OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1`,
  `OMNIKIT_EXPERIMENTAL_STATIC_ARRAYS=1`, `_THEOS_TARGET_SWIFT_RESOURCE_DIR`
  passed as a make argument): `0.0.1-23+debug_iphoneos-arm64.deb`, containing
  all 9 compatibility libraries under `/var/jb/Library/OmniKit/`.
- Installed on the iPad (replaces the previous 0.0.1-34+debug); Preferences
  opened (PID 81711), SpringBoard PID unchanged (36655), no crash reports.
- The Claude launchpatch chain rerun against the installed libraries again
  stops at the same SIGBUS in `libobjc map_images_nolock`
  (`Claude-2026-12-20-101457`); there is no launcher shim in the tweak yet.
