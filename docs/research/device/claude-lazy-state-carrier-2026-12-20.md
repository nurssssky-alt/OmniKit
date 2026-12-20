# libCore carrier with real bodies; the next zero stub is SwiftUI `LazyState`

Device: iPad6,4 / iPadOS 16.7.16 (20H392), ssh `ipad` (root). Binary: Claude
1.261204.19 (build 47469503860). Follows
`claude-string-validate-carrier-2026-12-20.md`, which ended at a SIGILL in the
`libCore.dylib` carrier at `+0x40d8` whose distinct-slot build named
`_swift_conformsToProtocol2`.

## What was built

`tools/research/ordinal-patch-probe/core-extras/build-combined.sh` rebuilds
`/var/jb/tmp/np/libCore.dylib` with a real body for every symbol Claude
actually calls, instead of a zero data alias. The bodies come from OmniKit's
existing sources:

| Symbol(s) | Body | Source |
| --- | --- | --- |
| `_$sSS9_validate_...` | Swift 5.8 `String._validate` | `core-extras/StringValidate.swift` |
| 12 `..._Ts5` Array AnyObject | Swift 5.8 specializations | `tools/research/array-specialization-58/specializations.swift` |
| `_$ss5NeverOSEsWP`, `_$ss5NeverOSesWP` | `Never: Codable` witnesses | `tools/research/never-codable-probe/figure.swift` |
| `_$ss20__StaticArrayStorageCN` | Swift 5.8 storage class | `Tweaks/Compatibility/SwiftCore/StaticArrayStorage.swift` |
| 5 metadata entry points | C forwards | `core-extras/core-runtime.c` (same bodies as `Tweaks/Compatibility/SwiftCore/Metadata/SwiftMetadata.c`) |
| `swift_willThrowTypedImpl`, `swift_getExtendedFunctionTypeMetadata` | C forwards | `core-extras/core-runtime.c` (same bodies as `tools/research/runtime-functions-probe/runtime.c`) |

The other 14 carrier exports (`RangeSet`, `UTF8Span`, `_swift_coroFrameAlloc`,
`_swift_runtimeSupportsNoncopyableTypes`) stay zero data in the shared
`_omnikit_core_stub_zero` slot; Claude does not call them yet.

### Build details worth knowing

- **`localize.py`**: the Swift 5.8 primary-file objects carry extra global
  definitions (stdlib copies like `_$ss23_ContiguousArrayStorageCfD`, the
  `_symbolic*` metadata, `___swift_reflection_version`) that collide when the
  four objects are linked into one dylib, and ld64 refuses to export the
  `N_PEXT` `@_silgen_name` definitions. `localize.py` clears `N_PEXT` on the
  listed exports and makes every other `N_SECT`+`N_EXT` definition local.
- **ld64.lld 21.1.6** (the `$HOME/.swiftpm/...` copy, not the Theos one) is
  required: it resolves the compiler-emitted `___isPlatformVersionAtLeast`
  builtin and binds `dyld_stub_binder` correctly. The Theos LLD 13 fails on
  the former, and with the 13.0 the reexport order binds `dyld_stub_binder` to
  `libswiftCore` (dyld then rejects it at load).
- **No `-lswiftCore`** on the link line: the Swift objects' SwiftCore
  references resolve through `-reexport_library $SDK/usr/lib/swift/libswiftCore.tbd`,
  exactly as the original carrier did. The exported symbol set is checked
  against the stub list after the link.

## Result: past `swift_conformsToProtocol2`

`OMNIKIT_PATHPAIRS="$(cat /var/jb/tmp/pairs.txt)" OMNIKIT_BASEPATCHES="0xaa4=00000000"`
with the 9 packaged `DYLD_INSERT_LIBRARIES`. Claude now runs much further —
SnowBoard loads, the metadata runtime resolves conformances.

It then dies at the next zero stub, in the **Observation carrier**:

```
Claude-2026-12-20-173959.ips.forced-by-frida
frame 0  liblibObservationc.dylib + 0x4000  "associated type descriptor for
         UIGestureRecognizerRepresentable.Coordinator" (shared zero slot)
frame 1  Claude + 0x221bf4
frame 2.. swift_getTypeByMangledNameInContextInMetadataState -> ...
exception EXC_BAD_INSTRUCTION (SIGILL)
```

That symbol name is again the first symtab entry at the shared slot. The
Observation carrier is the path-rewrite carrier for
`/usr/lib/swift/libswiftObservation.dylib` (`liblibObservationc.dylib`), which
`auto-carriers.py` stubbed with 9 zero aliases (the whole module) because
there is no SDK 16.5 TBD for it.

`build-observation-carrier.sh` rebuilds it to re-export the packaged
`/var/jb/Library/OmniKit/libswiftObservation.dylib` (OmniKit's real Observation
backport) instead of zero stubs. Rebuilding it moved the crash again —
proving the Observation stub was the prior cause:

```
Claude-2026-12-20-174226.ips.forced-by-frida
frame 0  libSwiftUIc.dylib + 0x4000  "associated type descriptor for
         UIGestureRecognizerRepresentable.Coordinator"
frame 1  Claude + 0x221bf4
```

## Next crash: SwiftUI `LazyState` metadata (Swift 6 API)

A distinct-slot diagnostic of the SwiftUI carrier (627 slots, `0x4000 + 8*i`)
named the real called symbol:

```
Claude-2026-12-20-174345.ips.forced-by-frida
frame 0  libSwiftUIc.dylib + 0x4a48   _$s7SwiftUI9LazyStateVMa
         (type metadata accessor for SwiftUI.LazyState)
frame 1  Claude + 0x221bf4
frame 2.. swift::MetadataCacheEntryBase<...>::doInitialization ->
         _swift_getGenericMetadata -> DecodedMetadataBuilder::createBoundGenericType
```

`pc = x16 = libSwiftUIc + 0x4a48` (the diagnostic slot), `far = 0` and
`esr = "Address size fault"`: the runtime dereferences the zero-filled
descriptor, i.e. a *data* stub, not a branch into zero code.

With the original SwiftUI carrier restored the crash reproduces at the shared
slot (`Claude-2026-12-20-174740.ips.forced-by-frida` / `Claude-2026-12-20-174856.ips.forced-by-frida`): `libSwiftUIc.dylib +
0x4000`, frame 1 `Claude + 0x221bf4` — the same `LazyState` call.

`SwiftUI.LazyState` is a Swift 6 SwiftUI API: it does not exist in the device's
iOS 16.7 SwiftUI dyld cache **nor in the iOS 16.5 SDK SwiftUI.tbd /
arm64-apple-ios.swiftinterface**. The SwiftUI carrier has 627 such zero stubs
for Swift 6 SwiftUI additions (`UIGestureRecognizerRepresentable`,
`LazyState`, …). Providing them is a SwiftUI 6 backport — a separate, much
larger scope than this iteration.

## State

- `/var/jb/tmp/np/libCore.dylib` = the combined carrier (real bodies for the
  23 called symbols, zero stubs for the 14 not-yet-implemented ones).
- `/var/jb/tmp/np/liblibObservationc.dylib` + `/var/jb/tmp/np/obs-real.dylib`
  = the Observation carrier re-exporting the packaged Observation backport.
- `/var/jb/tmp/np/libSwiftUIc.dylib`backup at `libSwiftUIc.dylib.bak-frida`;
  the original carrier is restored on the device.
- Nothing under `/var/containers` or `/var/jb/Library` was modified.

## Files

- `tools/research/ordinal-patch-probe/core-extras/build-combined.sh` — the
  combined libCore carrier build (+ `--push`).
- `tools/research/ordinal-patch-probe/core-extras/core-runtime.c` — the C
  forwards (metadata 5 + runtime functions 2).
- `tools/research/ordinal-patch-probe/core-extras/localize.py` — clear
  `N_PEXT`, localize the extra global definitions.
- `tools/research/ordinal-patch-probe/core-extras/build-observation-carrier.sh`
  — rebuild the Observation carrier to re-export the packaged backport.
- Device artifacts: `/var/jb/tmp/np/libCore.dylib`,
  `/var/jb/tmp/np/liblibObservationc.dylib`, `/var/jb/tmp/np/obs-real.dylib`.
