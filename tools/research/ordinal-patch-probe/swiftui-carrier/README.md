# SwiftUI identity-carrier probe

Research experiment, not a compatibility implementation. It asks whether an
inserted dylib that shares the install name `/System/Library/Frameworks/SwiftUI.framework/SwiftUI`
with the real framework can answer Claude's SwiftUI imports *without any
ordinal patch*, and if so what dyld fails on next.

`carrier.c` exports one extra symbol, `_$s7SwiftUI23CoordinateSpaceProtocolMp`
(the name the previous ordinal run reached), as a zero data stub. `build.sh`
links it with `-install_name /System/Library/Frameworks/SwiftUI.framework/SwiftUI`
and `-reexport_library` against the SDK SwiftUI stub
(`iPhoneOS16.5.sdk/System/Library/Frameworks/SwiftUI.framework/SwiftUI.tbd`,
1.5 MB text stub), so the image carries SwiftUI's identity and re-exports the
stub's exports. `test-device.sh` stages it under `/var/jb/tmp/ordtest` next to
the packaged adapters and runs `spawnpatch` from `../spawnpatch.c`.

## What was observed on iPad6,4 / iPadOS 16.7.16 (2026-12-19)

Claude 1.261204.19 (build 47469503860), 116 dependencies. Its SwiftUI import
ordinal is **66** (not 63; `LC_LOAD_DYLIB` #66 is
`/System/Library/Frameworks/SwiftUI.framework/SwiftUI`) and import #11
`_$ss20__StaticArrayStorageCN` is bound to ordinal 85 (`libswiftCore`). The
`CoordinateSpaceProtocolMp` import itself is ordinal 66.

| Run | Insert list | dyld outcome |
| --- | --- | --- |
| ordinal 0 | packaged adapters + carrier | `Symbol not found: _$ss20__StaticArrayStorageCN ... Expected in <...> /usr/lib/swift/libswiftCore.dylib` |
| ordinal 66 (unchanged entry) | packaged adapters + carrier | `Symbol not found: _$ss20__StaticArrayStorageCN ... Expected in <4C4C44DE-...> /var/jb/tmp/ordtest/carrier/libSwiftUI-carrier.dylib` |
| ordinal 100 + combined Observation carrier | all adapters + obs-real + carrier | `Symbol not found: _$s7SwiftUI4ViewMp ... Expected in <4C4C44DE-...> /var/jb/tmp/ordtest/carrier/libSwiftUI-carrier.dylib` |
| ordinal 100, **no** carrier | combined Observation carrier only | `Symbol not found: _$s7SwiftUI23CoordinateSpaceProtocolMp ... Expected in <25E5BD9F-...> /System/Library/Frameworks/SwiftUI.framework/SwiftUI` |

Crash reports (all `.ips.forced-by-frida`, newest first):

- `Claude-2026-12-19-213806.ips.forced-by-frida` - version-bumped carrier,
  `code:4, Symbol missing`, `Symbol not found: _$s7SwiftUI4ViewMp`, expected
  in `libSwiftUI-carrier-v.dylib`.
- `Claude-2026-12-19-213742.ips.forced-by-frida` - no carrier, `code:4,
  Symbol missing`, `Symbol not found: _$s7SwiftUI23CoordinateSpaceProtocolMp`,
  expected in system SwiftUI.
- `Claude-2026-12-19-213730.ips.forced-by-frida` - ordinal 100 with the
  carrier, `code:4, Symbol missing`, `Symbol not found: _$s7SwiftUI4ViewMp`,
  expected in the carrier image.
- `Claude-2026-12-19-213628.ips.forced-by-frida` - ordinal 66 with the
  carrier, `code:4, Symbol missing`, `Symbol not found:
  _$ss20__StaticArrayStorageCN`, expected in the carrier.
- `Claude-2026-12-19-213627.ips.forced-by-frida` - ordinal 0 baseline with
  the carrier, expected in `/usr/lib/swift/libswiftCore.dylib`.
- `Claude-2026-12-19-213945*.ips.forced-by-frida` - rerun of the two carrier
  controls; same results as the 213627/213628 pair.
- Earlier: `Claude-2026-12-19-212816*.ips.forced-by-frida`, `unknown library
  ordinal 125/123 ... when binding '_$ss20__StaticArrayStorageCN'`.

### Findings

1. **Inserting the carrier alone did redirect the SwiftUI identity.** In the
   ordinal-66 run the SwiftUI import did not fail; instead the static-array
   binding failed against the carrier, i.e. dyld matched the inserted image by
   install name and reported the carrier's UUID (`4C4C44DE-5555-3144-A10F-...`)
   as the expected image for a `SwiftUI`-identity symbol. The carrier is loaded
   in the crash report (`usedImages` contains `libSwiftUI-carrier.dylib`) and
   the system `SwiftUI.framework/SwiftUI` is *not* loaded in that run.
2. **The redirect does not solve the missing symbol.** The carrier replaced the
   shared-cache SwiftUI for that bind, and because the re-exported SDK stub
   does not export `_$s7SwiftUI4ViewMp` (or the rest of the cache's SwiftUI
   symbols), the next failure is `_$s7SwiftUI4ViewMp`, expected in the carrier.
   With the carrier absent the same run fails one symbol earlier on
   `_$s7SwiftUI23CoordinateSpaceProtocolMp` in system SwiftUI.
3. A version-bumped carrier (`-current_version 9999.0.0`) behaves the same:
   `_$s7SwiftUI4ViewMp` in `libSwiftUI-carrier-v.dylib`.

So install-name matching works for re-pointing a SwiftUI import at an inserted
image, but any carrier that takes that identity must supply the whole SwiftUI
surface Claude imports from the 8.1.13 cache, not only the one new symbol.
The failure moved from `CoordinateSpaceProtocolMp` to `ViewMp` only because the
previous run's donor (the combined Observation carrier) is not present in the
ordinal-66 run; see the last table row for the apples-to-apples comparison.

## Limits

- Same device/dyld/build as `../README.md`; no claim for other versions.
- The extra export is a zero stub and the re-export is the SDK 16.5 stub, so
  the image is a loader probe, not a SwiftUI implementation.
- The carrier was staged in `/var/jb/tmp/ordtest` and removed afterwards;
  nothing under `/var/containers` or `/var/jb/Library` was changed.
