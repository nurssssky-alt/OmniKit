# SwiftUI carrier extras: real bodies for the Swift 6 SwiftUI symbols Claude calls

Research probe for `/var/jb/tmp/np/libSwiftUIc.dylib`, the SwiftUI
path-rewrite carrier of `/System/Library/Frameworks/SwiftUI.framework/SwiftUI`
installed by `launchpatch`.  The original carrier (`auto-carriers.py`) re-exports
the iPhoneOS 16.5 SwiftUI TBD and adds 627 zero-data aliases for the SwiftUI
symbols Claude imports that the 16.5 TBD (and the 16.7 dyld cache) do not
export.  A zero data alias is only a loader-level placeholder: a call into it
raises SIGILL (`libSwiftUIc.dylib+0x4000`, see
`../../../../docs/research/device/claude-lazy-state-carrier-2026-12-20.md`).

This directory builds the carrier with real Swift 5.8 bodies for the symbols
Claude actually calls at runtime.

| Symbol | Body | Source |
| --- | --- | --- |
| `_$s7SwiftUI9LazyStateVMa` | Swift 5.8 `SwiftUI.LazyState<Value>` metadata accessor | `LazyState.swift` |
| `_$s7SwiftUI8BindableVMa` | Swift 5.8 `SwiftUI.Bindable<Value>` metadata accessor | `Bindable.swift` |

Both definitions are a `public struct` with a single `wrappedValue` stored
property in `-module-name SwiftUI`; the Swift 5.8 compiler emits the same
mangling the Swift 6 SwiftUI binary uses (`$s7SwiftUI9LazyStateVMa`,
`$s7SwiftUI8BindableVMa`), because the mangling depends only on module,
name and generic signature.  The accessor returns a generic value metadata
record for the struct (1 stored value, layout built by `swift_initStructMetadata`),
adequate for any `LazyState`/`Bindable` value; the real SwiftUI body of
`LazyState` is a property wrapper around `Value` and matches that shape.

## Files

| File | Purpose |
| --- | --- |
| `LazyState.swift` | Swift 5.8 module-`SwiftUI` definition of `struct LazyState<Value>` |
| `Bindable.swift` | Swift 5.8 module-`SwiftUI` definition of `struct Bindable<Value>` |
| `swiftui-stubs.txt` | the 627 original carrier exports (exports trie order) plus `_omnikit_swiftui_stub_zero` |
| `build-carrier.sh` | build the SwiftUI carrier with the real bodies; `--push` copies to the iPad |
| `libSwiftUIc.dylib` | build output (git-ignored) |

## Build

```sh
./build-carrier.sh [--push]
```

- Swift 5.8 Linux `swift-frontend` at
  `$HOME/.cache/omnikit-theos/toolchain/linux/iphone/bin/swift-frontend`,
  iPhoneOS 16.5 SDK at `$HOME/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk`.
- Compiles each `swiftui-extras/<Name>.swift` in module `SwiftUI`
  (`-parse-as-library -enable-library-evolution -swift-version 5 -O`).
- `localize.py` from `../core-extras/` clears `N_PEXT` on the listed exports
  and makes every other definition local.
- Links with `ld64.lld` 21.1.6, `-install_name /var/jb/tmp/np/libSwiftUIc.dylib`,
  re-exporting the SDK SwiftUI TBD (as the original carrier does) plus the
  `libswiftCore` and `libswift_Concurrency` TBDs that the Swift object's
  runtime references bind to, and an `-exported_symbols_list` with every
  original carrier name plus the real bodies.  `ldid -S` signs it.
- The export set is checked against `swiftui-stubs.txt` after the link
  (627 names, `_omnikit_swiftui_stub_zero` itself is not exported).

Device install: `--push` copies the dylib over
`/var/jb/tmp/np/libSwiftUIc.dylib`.  The original carrier stays on the device
as `/var/jb/tmp/np/libSwiftUIc.dylib.bak-frida` (md5
`0832a7aefa7eb9320bdabbf87d56a3f1`); it can also be rebuilt with
`auto-carriers.py build /System/Library/Frameworks/SwiftUI.framework/SwiftUI`.
Nothing under `/var/containers` or `/var/jb/Library` is touched.

## Device result

Run command (standard `launchpatch`):

```sh
cd /var/jb/tmp && OMNIKIT_PATHPAIRS="$(cat pairs.txt)" OMNIKIT_BASEPATCHES="0xaa4=00000000" ./launchpatch \
  /var/containers/Bundle/Application/DF775A91-E862-4A80-8C4A-FC4DFBEFBDAE/Claude.app/Claude \
  "DYLD_LIBRARY_PATH=/var/jb/Library/OmniKit" \
  "DYLD_INSERT_LIBRARIES=/var/jb/tmp/oth/libswiftObservation.dylib:..."
```

With the original carrier the crash was SIGILL at `libSwiftUIc.dylib+0x4000`
(shared zero slot, `LazyState` metadata accessor).  After the first build
(only `LazyState`) the crash moved to a different slot of the same carrier
(`Claude-2026-12-20-175435.ips.forced-by-frida`, named
`UIGestureRecognizerRepresentable.UIGestureRecognizerType` — the shared-slot
symbolizer artifact).  A distinct-slot diagnostic carrier (each of the 626
remaining aliases at `0x4000+8*i`) ran past the carrier and crashed at
`0x4c50`, i.e. `_$s7SwiftUI8BindableVMa` (`Claude-2026-12-20-175524.ips.forced-by-frida`).

With both bodies the SIGILL in the SwiftUI carrier is gone.  The next crash is
no longer in the carrier: see
`../../../../docs/research/device/claude-lazy-state-carrier-2026-12-20.md`.

## Limits

- arm64, iOS 16 only, this Claude build (1.261204.19) and the iOS 16.7.16
  dyld cache only.
- Only the two metadata accessors are real; the other 625 carrier exports
  stay zero data and still raise SIGILL if called.
- The `LazyState`/`Bindable` structs are layout-compatible stubs (one stored
  property), not the real SwiftUI property wrappers.  Claude only requests
  type metadata at this point; the wrapped-value accessors are still the
  zero stubs.
- The carrier re-exports the Full SDK 16.5 SwiftUI TBD as before; the real
  SwiftUI cache image is loaded through it (`LC_REEXPORT_DYLIB`).
