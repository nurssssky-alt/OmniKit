# libCore carrier extras: real bodies for every called symbol (Swift 5.8)

Research probe for the `/var/jb/tmp/np/libCore.dylib` carrier of
`/usr/lib/swift/libswiftCore.dylib` (see
`../../../../docs/research/device/claude-sigill-bzero-2026-12-20.md` and
`../../../../docs/research/device/claude-string-validate-carrier-2026-12-20.md`).
The carrier re-exports the iPhoneOS 16.5 `libswiftCore.tbd` and adds the
symbols Claude imports that the 16.7 runtime does not export. A zero data
stub is only a loader-level placeholder: a **call** into it raises SIGILL.

This directory builds the carrier two ways:

- `build-combined.sh` (current, device-installed): a real body for every
  symbol Claude actually calls — the `String._validate` body, the 12 Array
  AnyObject specializations, the Never witness tables, the static array
  storage class, the 5 metadata entry points and the 2 runtime functions.
  The remaining 14 carrier exports (RangeSet, UTF8Span,
  `_swift_coroFrameAlloc`, `_swift_runtimeSupportsNoncopyableTypes`) keep
  their zero stub.
- `build.sh` (earlier build): only `String._validate` is real; the other 40
  exports stay zero stubs. Keep it for the `_validate`-only comparison.

## Combined build (`build-combined.sh`)

| Symbol(s) | Body | Source |
| --- | --- | --- |
| `_$sSS9_validate_...` | Swift 5.8 `String._validate` | `StringValidate.swift` |
| 12 `..._Ts5` Array AnyObject | Swift 5.8 specializations | `tools/research/array-specialization-58/specializations.swift` |
| `_$ss5NeverOSEsWP`, `_$ss5NeverOSesWP` | `Never: Codable` witnesses | `tools/research/never-codable-probe/figure.swift` |
| `_$ss20__StaticArrayStorageCN` | Swift 5.8 storage class | `Tweaks/Compatibility/SwiftCore/StaticArrayStorage.swift` |
| 5 metadata entry points | C forwards | `core-runtime.c` (same bodies as `Tweaks/Compatibility/SwiftCore/Metadata/SwiftMetadata.c`) |
| `swift_willThrowTypedImpl`, `swift_getExtendedFunctionTypeMetadata` | C forwards | `core-runtime.c` (same bodies as `tools/research/runtime-functions-probe/runtime.c`) |

```sh
./build-combined.sh [--push]
```

Three details the build has to get right:

- **`localize.py`** clears `N_PEXT` on the listed exports (ld64 refuses to
  export them otherwise) and makes every other `N_SECT`+`N_EXT` definition
  local. The four Swift 5.8 primary-file objects otherwise collide on shared
  stdlib copies (`_$ss23_ContiguousArrayStorageCfD`, `_sSp12deinitialize...`)
  and export `_symbolic*` / `___swift_reflection_version`.
- **ld64.lld 21.1.6** is required: it resolves the compiler-emitted
  `___isPlatformVersionAtLeast` builtin (Theos LLD 13 fails) and binds
  `dyld_stub_binder` correctly. With the 13.0 the reexport order bound
  `dyld_stub_binder` to `libswiftCore`, which dyld rejects at load.
- **No `-lswiftCore`** on the link line: the Swift objects' SwiftCore
  references resolve through `-reexport_library` of
  `$SDK/usr/lib/swift/libswiftCore.tbd`, as in the original carrier. The
  exported symbol set is checked against `libCore-stubs.txt` after the link
  (41 names).

`build-observation-carrier.sh` is the sibling for the
`/usr/lib/swift/libswiftObservation.dylib` path-rewrite carrier: the
Observation module has no SDK 16.5 TBD so `auto-carriers.py` stubbed all nine
symbols, and the carrier now re-exports the packaged
`/var/jb/Library/OmniKit/libswiftObservation.dylib` backport instead
(`/var/jb/tmp/np/obs-real.dylib` + the re-export carrier).

Device result and the next crash (SwiftUI `LazyState` metadata) are in
`../../../../docs/research/device/claude-lazy-state-carrier-2026-12-20.md`.

### Earlier build (`build.sh`), `_validate` only

## Files

| File | Purpose |
| --- | --- |
| `StringValidate.swift` | Swift 5.8 body of `String._validate<A>(_:as:)` |
| `libCore-stubs.txt` | the 41 carrier exports (40 zero-slot aliases + `_omnikit_core_stub_zero`) from the pre-existing carrier |
| `build-combined.sh` | combined real-body carrier build; `--push` copies it to the iPad |
| `core-runtime.c` | the C forwards for the 5 metadata entry points and the 2 runtime functions |
| `localize.py` | clear `N_PEXT` on the listed exports, localize the extra global definitions |
| `build-observation-carrier.sh` | rebuild the Observation path-rewrite carrier to re-export the packaged Observation backport |
| `build.sh` | the earlier `_validate`-only carrier build; `--push` copies it to the iPad |
| `diag-slots.py` | builds a diagnostic carrier with a distinct zero slot per alias, to name the symbol a shared-slot crash really hit |
| `libCore.dylib`, `liblibObservationc.dylib`, `obs-real.dylib` | build outputs (git-ignored) |

## Implementation

```swift
extension String {
    @inline(never)
    @_silgen_name("$sSS9_validate_2asSSSgSRy8CodeUnitQzG_xmts16_UnicodeEncodingRzlFZ")
    internal static func _validate<A: _UnicodeEncoding>(
        _ buffer: UnsafeBufferPointer<A.CodeUnit>, as: A.Type
    ) -> String? {
        return String._fromCodeUnits(buffer, encoding: A.self, repair: false)?.0
    }
}
```

`@_silgen_name` supplies the exact Swift 5.8 mangling of the Swift 6 signature
(checked with `swift-demangle`: `static Swift.String._validate<A where A:
Swift._UnicodeEncoding>(_: Swift.UnsafeBufferPointer<A.CodeUnit>, as: A.Type)
-> Swift.String?`). The compiler emits the symbol as text at `__TEXT+0x4000`.

The body delegates to the Swift 5.8 stdlib's own generic decoder:
`String._fromCodeUnits(_:encoding:repair:)` is `@inline(never) internal` and
exported by the 16.7 runtime. With `repair: false` it returns `nil` for
invalid code units and a `String` otherwise, which is `_validate`'s whole
contract (UTF-8 strict decoding, UTF-16 surrogate pairs, UTF-32 scalar
range for any `_UnicodeEncoding`).

## Build

```sh
./build.sh [--push]
```

- Swift 5.8 Linux `swift-frontend` at
  `$HOME/.cache/omnikit-theos/toolchain/linux/iphone/bin/swift-frontend`,
  iPhoneOS 16.5 SDK at `$HOME/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk`.
- Builds `Swift.swiftmodule` from the SDK interface through
  `Tweaks/Compatibility/SwiftCore/swift58_layout.py`, then compiles the
  primary file in module `Swift` (`-parse-stdlib -parse-as-library
  -enable-library-evolution -swift-version 5 -O`), the same recipe as
  `tools/research/array-specialization-58`.
- Swift 5.8 marks the `@_silgen_name` definition `N_PEXT`; `unhide.py` from
  `array-specialization-58` clears that bit so ld64 will export it.
- Links with `ld64.lld` 21.1.6
  (`$HOME/.swiftpm/swift-sdks/darwin.artifactbundle/toolset/bin/orig/ld64.lld`),
  `-install_name /var/jb/tmp/np/libCore.dylib`,
  `-reexport_library $SDK/usr/lib/swift/libswiftCore.tbd`, and an
  `-exported_symbols_list` so the carrier exports exactly the original 41
  names (40 zero-slot aliases + `_omnikit_core_stub_zero`). `ldid -S` signs it.

Those seven `libswiftCore` binds the Swift object needs
(`_$sSS14_fromCodeUnits...`, `_swift_getAssociatedTypeWitness`,
`_swift_getWitnessTable`, `_$sSRMa`, `_$sSRyxGSlsMc`,
`_$s8CodeUnits16_UnicodeEncodingPTl`, `_$ss16_UnicodeEncodingTL`) go through
the carrier's `LC_REEXPORT_DYLIB` of `libswiftCore.dylib`, i.e. the 16.7
runtime, all of which are in the 16.5 TBD.

Resulting layout (identical symbol set to the original carrier):

```
llvm-objdump --macho --exports-trie libCore.dylib | grep 0x
0x00004000  _$sSS9_validate_2asSSSgSRy8CodeUnitQzG_xmts16_UnicodeEncodingRzlFZ   # real code
0x000040D8  ... (39 zero-stub aliases + _omnikit_core_stub_zero)                # __const zeros
llvm-objdump --macho --dyld-info libCore.dylib   # all binds -> libswiftCore
```

Device install (measured): the device previously had the carrier at
`/var/jb/tmp/np/libCore.dylib`; a backup is kept at
`/var/jb/tmp/np/libCore.dylib.orig`. `--push` copies the new dylib over
`/var/jb/tmp/np/libCore.dylib`. Nothing under `/var/containers` or
`/var/jb/Library` was touched.

## Device result

Run command: the one in `docs/research/device/claude-sigill-bzero-2026-12-20.md`
(`OMNIKIT_PATHPAIRS="$(cat pairs.txt)" OMNIKIT_BASEPATCHES="0xaa4=00000000"`).
Crash reports `Claude-2026-12-20-171849.ips.forced-by-frida` and
`Claude-2026-12-20-172330.ips.forced-by-frida`:

- exception `EXC_BAD_INSTRUCTION` / SIGILL, thread `com.apple.root.user-initiated-qos`
- frame 0: `libCore.dylib+0x40d8` (the shared zero-data slot) — **not** `0x4000`
- frame 1: `Claude+0x4bf28` (same caller as the previous `_validate` crash)
- registers at the fault: `x16 = libCore+0x40d8`, `x0` a heap pointer,
  `x1 = x19 = 0x190171c94` (libswiftCore `protocol descriptor for Equatable`)

The previous crash at `0x4000` was **not** necessarily `_validate`: all 40
aliases shared that address and the crash symbolizer names the first symtab
entry at it (`_validate` was first). To name the symbol Claude really calls, a
diagnostic carrier gave each of the 39 remaining aliases its own zero slot
(`0x40d8`, `0x40e0`, ... in `libCore-stubs.txt` order). It crashed at
`libCore+0x41c8`, the unique slot of **`_swift_conformsToProtocol2`**
(`Claude-2026-12-20-172243.ips.forced-by-frida`). That symbol is a normal
`__DATA_CONST __got` bind import in Claude (`0x1049B9698`, libswiftCore) that
the 16.5 `libswiftCore.tbd` omits.

So `String._validate` now works (it is real code at `0x4000`), but the call
that crashed before never reached it; the next zero stub Claude actually
calls is `swift_conformsToProtocol2`, and that is the next thing to implement
(or to avoid). The distinct-slot build is the way to disambiguate any shared
zero slot.

## Limits

- arm64, iOS 16 only, this Claude build (1.261204.19) and the iOS 16.7.16
  libswiftCore only.
- Only `String._validate` is replaced; the other 40 carrier exports (39 zero
  stubs + `_omnikit_core_stub_zero`) stay zero data and still raise SIGILL if
  called — in particular `_swift_conformsToProtocol2`, which is what Claude
  actually calls next.
- The `_validate` crash in the previous note was a symbolizer artifact of the
  shared zero slot (see above); this carrier still gives `_validate` a real
  body so that name is no longer a zero alias.
- `String._fromCodeUnits(_:encoding:repair:)` is a Swift 5.8 stdlib internal,
  not ABI-stable API; this build depends on the 16.7 runtime keeping that
  symbol (it resolves, per the device run).
