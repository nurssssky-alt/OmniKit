# SwiftUI carrier: real `LazyState` / `Bindable` metadata; the next crash is a libswiftCore runtime abort (2026-12-20)

Device: iPad6,4 / iPadOS 16.7.16 (20H392), ssh `ipad` (root). Binary: Claude
1.261204.19 (build 47469503860). Follows
`claude-lazy-state-carrier-2026-12-20.md`, which ended at a SIGILL in the
`libSwiftUIc.dylib` SwiftUI carrier at the shared zero slot `0x4000`, named
`_$s7SwiftUI9LazyStateVMa` (type metadata accessor for `SwiftUI.LazyState`,
reached from `_swift_getGenericMetadata`).

## What was changed

`tools/research/ordinal-patch-probe/swiftui-extras/` (new) rebuilds
`/var/jb/tmp/np/libSwiftUIc.dylib` with real Swift 5.8 bodies for the Swift 6
SwiftUI type metadata accessors Claude calls:

| Symbol | Body | Source |
| --- | --- | --- |
| `_$s7SwiftUI9LazyStateVMa` | Swift 5.8 `SwiftUI.LazyState<Value>` | `swiftui-extras/LazyState.swift` |
| `_$s7SwiftUI8BindableVMa` | Swift 5.8 `SwiftUI.Bindable<Value>` | `swiftui-extras/Bindable.swift` |

Both are `public struct` with one `wrappedValue` stored property compiled with
`-module-name SwiftUI -enable-library-evolution -swift-version 5 -O`; the
compiler emits the same mangling as the Swift 6 SwiftUI (`$s7SwiftUI9LazyStateVMa`,
`$s7SwiftUI8BindableVMa`), so the accessors are the real ABI symbol, and the
metadata accessor returns a real generic value metadata record built by
`swift_initStructMetadata`.  Build details and limits: `swiftui-extras/README.md`.

The other 625 original carrier exports stay zero data.  `_omnikit_swiftui_stub_zero`
is not exported, matching the original carrier.  The carrier re-exports the SDK
16.5 SwiftUI TBD as before, plus the SDK `libswiftCore`/`libswift_Concurrency`
TBDs that the Swift object's runtime references bind to.

## Result: past the SwiftUI carrier zero stubs

Rerun with the standard command from
`claude-sigill-bzero-2026-12-20.md`:

```
cd /var/jb/tmp && OMNIKIT_PATHPAIRS="$(cat pairs.txt)" OMNIKIT_BASEPATCHES="0xaa4=00000000" ./launchpatch \
  /var/containers/Bundle/Application/DF775A91-E862-4A80-8C4A-FC4DFBEFBDAE/Claude.app/Claude \
  "DYLD_LIBRARY_PATH=/var/jb/Library/OmniKit" \
  "DYLD_INSERT_LIBRARIES=/var/jb/tmp/oth/libswiftObservation.dylib:/var/jb/tmp/oth/libswiftSynchronization.dylib:/var/jb/tmp/oth/libswift_errno.dylib:/var/jb/tmp/oth/libswift_signal.dylib:/var/jb/tmp/oth/libswift_stdio.dylib:/var/jb/tmp/oth/libOmniKitSwiftMetadata.dylib:/var/jb/tmp/oth/libOmniKitStaticArrays.dylib:/var/jb/tmp/oth/libOmniKitSwiftUI.dylib:/var/jb/tmp/oth/libOmniKitSymbols.dylib"
```

1. With only `LazyState` real, the crash moved to a different address of the
   same carrier: `libSwiftUIc.dylib+0x42a0`
   (`Claude-2026-12-20-175435.ips.forced-by-frida`), named
   `associated type descriptor for UIGestureRecognizerRepresentable.UIGestureRecognizerType`
   — the first symtab entry at the shared zero slot, the same symbolizer
   artifact as before.  A distinct-slot diagnostic build (each of the 626
   remaining aliases at its own `0x4000 + 8*i` slot, cf.
   `core-extras/diag-slots.py`) then crashed at `0x4c50`
   (`Claude-2026-12-20-175524.ips.forced-by-frida`), the unique slot of
   `_$s7SwiftUI8BindableVMa` (type metadata accessor for `SwiftUI.Bindable`).
   `pc = x16 = libSwiftUIc + 0x4c50`, `esr = Address size fault`, `far = 0`.
2. With both bodies, the SIGILL in the SwiftUI carrier is gone.  The crash
   moved out of the carrier entirely into `libswiftCore`/real `SwiftUI`:

   ```
   Claude-2026-12-20-180025.ips.forced-by-frida
   Claude-2026-12-20-180053.ips.forced-by-frida
   exception  EXC_CRASH (SIGABRT), asi: abort() called
   thread     com.apple.main-thread
   frame 0..  __pthread_kill -> pthread_kill -> abort -> swift::fatalError
   frame 5    swift_getAssociatedTypeWitnessSlowImpl(...)  (libswiftCore)
   frame 6    swift_getAssociatedTypeWitness               (libswiftCore)
   frame 7    DecodedMetadataBuilder::createDependentMemberType
   frame 8..  TypeDecoder::decodeMangledType -> swift_getTypeByMangledNodeImpl
   frame 13   swift_getAssociatedTypeWitnessSlowImpl (...)
   frame 14   swift_getAssociatedTypeWitness
   frame 15.. SwiftUI  (real cache SwiftUI frames, imageIndex 68)
   frame 29   Claude+0x222fcc
   frame 30   Claude+0x4028
   ```

   `swift_getAssociatedTypeWitnessSlowImpl` calls `swift::fatalError` when an
   associated type witness it needs cannot be resolved, i.e. the metadata
   demangling walks an associated type of a protocol conformance that the
   16.7 runtime does not have (a Swift 6 SwiftUI protocol conformance).  This
   is a real `libswiftCore` runtime abort, not a zero stub.
3. A third run (`Claude-2026-12-20-180003.ips.forced-by-frida`) shows the other
   thread state at the same point: a 511-deep `_dispatch_client_callout`
   recursion on a GCD worker thread whose leaf is
   `swift_conformsToProtocol` -> `_getWitnessTable` -> `MetadataAllocator::Allocate`
   -> `swift_slowAlloc.cold.1` -> `__builtin_trap` (`asi: Could not allocate
   memory.`).  Claude+0x4bf28 is the caller.  The runtime recurses through
   GCD continuations until the allocation fails; this is the same conformance
   lookup path in `libswiftCore` on a different thread.

## State

- `/var/jb/tmp/np/libSwiftUIc.dylib` = the new SwiftUI carrier (627 exports,
  `LazyState` and `Bindable` metadata accessors real, 625 zero stubs).
- `/var/jb/tmp/np/libCore.dylib`, `liblibObservationc.dylib`, `obs-real.dylib`
  unchanged from `claude-lazy-state-carrier-2026-12-20.md`.
- The original SwiftUI carrier stays on the device as
  `/var/jb/tmp/np/libSwiftUIc.dylib.bak-frida` (md5
  `0832a7aefa7eb9320bdabbf87d56a3f1`); it can also be rebuilt with
  `auto-carriers.py build /System/Library/Frameworks/SwiftUI.framework/SwiftUI`.
- Nothing under `/var/containers` or `/var/jb/Library` was modified.

## Next steps

- The remaining crash is in `libswiftCore`'s conformance/associated-type
  runtime: `swift_getAssociatedTypeWitnessSlowImpl` fatal errors on a missing
  associated type of a Swift 6 SwiftUI protocol conformance reached from real
  `SwiftUI` frames, and a concurrent `swift_conformsToProtocol` recursion runs
  out of memory.  Both need the missing SwiftUI conformances (the 627 SwiftUI
  symbols are mostly protocol requirements/witness tables, cf.
  `swiftui-extras/swiftui-stubs.txt`) rather than more metadata accessors.
- The next SwiftUI symbols to implement are the ones the surviving SwiftUI
  frames call through `swift_getAssociatedTypeWitness`; the real cache
  SwiftUI image (imageIndex 68 in the crash report) is now the caller.

## Files

- `tools/research/ordinal-patch-probe/swiftui-extras/build-carrier.sh` — the
  SwiftUI carrier build (+ `--push`).
- `tools/research/ordinal-patch-probe/swiftui-extras/LazyState.swift`,
  `Bindable.swift` — the Swift 5.8 definitions.
- `tools/research/ordinal-patch-probe/swiftui-extras/swiftui-stubs.txt` — the
  627 original carrier exports.
- Device artifacts: `/var/jb/tmp/np/libSwiftUIc.dylib`.
