# Claude past SwiftUI: path-patched re-export carrier (2026-12-19)

## What was done

Root helper `tools/research/ordinal-patch-probe/pathpatch.c` (built with
SwiftPM's `ld64.lld`, signed with `task_for_pid-allow`):

1. spawns Claude `POSIX_SPAWN_START_SUSPENDED`;
2. rewrites the LC_LOAD_DYLIB path of dependency 66
   `/System/Library/Frameworks/SwiftUI.framework/SwiftUI` in memory to
   `/var/jb/tmp/np/libSwiftUIc.dylib` (the path fits the original 80-byte
   command);
3. patches import ordinals (same code as `spawnpatch.c`);
4. resumes.

`libSwiftUIc.dylib` is a carrier with **its own install name**
(`/var/jb/tmp/np/libSwiftUIc.dylib`) that `LC_REEXPORT_DYLIB`s the real
system SwiftUI (`/System/Library/Frameworks/SwiftUI.framework/SwiftUI`, from
the dyld cache) and exports the extra missing SwiftUI symbol
`_$s7SwiftUI23CoordinateSpaceProtocolMp` as a stub.

Other adapters inserted from `/tmp/pkgcompat/...` (packaged experimental
libraries) via `DYLD_INSERT_LIBRARIES`; `libswiftObservation` replaced by the
ordinal-probe `combined` carrier (real Observation + static-array alias);
patch `_$ss20__StaticArrayStorageCN` 85 → 100; `DYLD_LIBRARY_PATH` added for
the carrier's own `@rpath/obs-real.dylib`.

## Result

dyld now resolves all SwiftUI imports through our re-export carrier (real
system SwiftUI re-exported, so View/CoordinateSpace etc. are native) and past
the static-array alias. The next failure is the genuinely missing SwiftUI 18
API:

```
Symbol not found: _$s7SwiftUI19UIViewRepresentableP14_layoutOptionsyAA013_PlatformViewd6LayoutF0V0C4TypeQzFZTq
  Referenced from: Claude
  Expected in:     .../np/libSwiftUIc.dylib
```

(`Claude-2026-12-19-2152001.ips.forced-by-frida`, `215211`). That symbol is one
of the 627 unclassified SwiftUI strong requirements in
`docs/research/claude-requirements.json` (family SwiftUI.View).

## Meaning

The loader chain is now complete in principle: an identity carrier for a
system framework can re-export the real framework and supply the missing
names. The remaining work is implementation content for the missing SwiftUI
symbols (627 strong + weak) and the other frameworks, not loader mechanics.
