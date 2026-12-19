# Ordinal patch probe

Research experiment, not a compatibility implementation. It tests whether the
library ordinal of one chained-fixup import can be changed in memory while a
spawned process is still suspended, before dyld runs, so that a missing
libswiftCore import (`_$ss20__StaticArrayStorageCN`) binds to an inserted
library instead of `libswiftCore`.

The mechanism was verified on an owned arm64 client on iPad6,4 / iPadOS
16.7.16 (20H392), then applied to Claude 1.261204.19 (build 47469503860). Every
file the device scripts create stays under `/var/jb/tmp/ordtest`; nothing
under `/var/containers` or `/var/jb/Library` is modified.

## Why the ordinal is writable

`LC_DYLD_CHAINED_FIXUPS` stores each import as a 32-bit entry: the library
ordinal in the low byte, a weak-import bit, then the symbol name offset (for
`imports_format` 1, `symbols_format` 0). The table lives in `__LINKEDIT`,
which the kernel maps read-only; while the target is suspended the helper makes
that page writable, writes the new ordinal byte, and resumes. dyld then reads
the modified entry for that import, as the `unknown library ordinal N` errors
below show.

## Files

| File | Purpose |
| --- | --- |
| `client.c` | arm64 client importing `_$ss20__StaticArrayStorageCN` from libswiftCore, printing the bound address |
| `provider.c` | stub dylib exporting that name with the packaged library's install name `@rpath/libOmniKitStaticArrays.dylib` |
| `combined.c` | research-only Observation-identity carrier that also exports the alias |
| `spawnpatch.c` | root helper: `posix_spawn` with `POSIX_SPAWN_START_SUSPENDED`, `task_for_pid`, import lookup, ordinal patch, resume |
| `entitlements.plist` | `get-task-allow` and `task_for_pid-allow`, required for `task_for_pid` on this device |
| `build.sh` | builds all artifacts for arm64 iOS into `OUT` (default `/tmp/omnikit-ordinal-patch`) |
| `test-client-device.sh` | client controls on the iPad (baseline, insertion-only, provider-as-dependency) |
| `test-claude-device.sh` | Claude ordinal runs and the combined-identity control |

`spawnpatch` usage: `spawnpatch <path> <symbol> <new-ordinal> [NAME=VALUE ...]`.
An ordinal of `0` leaves the entry unchanged and is the baseline control.

Two LLD details matter. The Theos toolchain's `ld64.lld` 13 does not emit
`LC_DYLD_CHAINED_FIXUPS` for these links, so `build.sh` uses LLD 21 from the
SwiftPM darwin artifact bundle. The SDK's `mach/mach_vm.h` is a masked stub, so
`spawnpatch.c` uses the `vm_read_overwrite`/`vm_write`/`vm_region_64` calls
from `mach/vm_map.h`. An ad-hoc-signed helper without `task_for_pid-allow`
gets `KERN_FAILURE` (5) from `task_for_pid` even when `kern.tfp.policy` is 2.

## Client result

The owned `client` has three dependencies: `libswiftCore` (1),
`libSystem.B.dylib` (2), `libobjc.A.dylib` (3).

| Case | Result |
| --- | --- |
| unpatched, no insert | `Symbol not found: _$ss20__StaticArrayStorageCN ... Expected in /usr/lib/swift/libswiftCore.dylib` |
| insert `libOmniKitStaticArrays.dylib`, ordinal 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 20, 50, 100, 200, 250 | `unknown library ordinal N` |
| `client4` (provider linked as dependency 4), unpatched ordinal 1 | `Symbol not found ... libswiftCore` |
| `client4`, ordinal patched to 4, packaged provider on `DYLD_LIBRARY_PATH` | prints `static-storage-metadata: 0x102f740a0` (the address varies per run), exits 0 |

The working ordinal is **4**, the provider's index in the target's own
dependency table. An image added only through `DYLD_INSERT_LIBRARIES` is not
in that table, so it cannot be addressed by ordinal on this dyld: the same
insert list with a 3-dependency client fails `unknown library ordinal` for
every value tried.

## Claude result

Claude's chained fixups: `dataoff` 80134144, `datasize` 583800, imports at
offset 888, symbols at offset 44420, 10883 imports, formats 1/0. Import #11 is
`_$ss20__StaticArrayStorageCN`, ordinal 85 (`/usr/lib/swift/libswiftCore.dylib`);
all 2605 locations share it. Its 116 dependency ordinals come from its own
load commands. All nine packaged libraries were inserted with
`DYLD_INSERT_LIBRARIES`.

| Patched ordinal | dyld outcome |
| --- | --- |
| 85 | `Symbol not found ... libswiftCore.dylib` (control, same as baseline) |
| 117–125 | `unknown library ordinal N when binding '_$ss20__StaticArrayStorageCN'` |
| 67 | `Symbol not found ... Expected in .../all/libOmniKitSymbols.dylib` |
| 100 | `... Expected in .../all/libswiftObservation.dylib` |
| 104 | `... Expected in .../all/libswiftSynchronization.dylib` |
| 114, 115, 116 | `... Expected in .../all/libswift_errno.dylib`, `libswift_stdio.dylib`, `libswift_signal.dylib` |

Two distinct facts show up here:

- Ordinals above the 116-dependency table are rejected outright, even with
  all nine images inserted, so no patched ordinal alone reaches the `@rpath`
  provider image.
- A patched ordinal *does* bind to an inserted image when that image carries
  the install name of the dependency the ordinal names. Ordinals 67, 100, 104,
  114, 115 and 116 point at the packaged adapters because each replaces the
  missing iOS 16 library under the same identity.

The packaged adapters do not export `_$ss20__StaticArrayStorageCN`, so none of
those bindings resolved it. As an additional check, a research-only
`libswiftObservation.dylib` (install name `/usr/lib/swift/libswiftObservation.dylib`)
was built that re-exports the packaged Observation library and also exports the
static-array alias, and ordinal 11 was patched to 100:

- ordinal 0 baseline with that image: still `Symbol not found: _$ss20__StaticArrayStorageCN ... libswiftCore.dylib`;
- ordinal 100: dyld got past the static-array import and failed on the next
  missing name, `_$s7SwiftUI23CoordinateSpaceProtocolMp`, in
  `/System/Library/Frameworks/SwiftUI.framework/SwiftUI`
  (`code:4, namespace: DYLD, Symbol missing`; report
  `Claude-2026-12-19-212552.ips.forced-by-frida`).

So an ordinal patch can redirect an existing two-level import to an inserted
image, but only when that image supplies the identity of a dependency the
target already names; with the shipped packaged libraries, no such image
exports the static-array metadata. The combined carrier is a loader-mechanism
probe, not a Swift ABI fix: the alias points at a zero stub, and the next
dyld failure (`SwiftUI.CoordinateSpaceProtocolMp`) is outside this experiment.

## Limits

- Tested only on this iPad6,4 / iPadOS 16.7.16 and this Claude build; no claim
  for other dyld versions, other binaries, arm64e, or non-iOS targets.
- `spawnpatch` changes a page that the kernel maps read-only and relies on a
  `task_for_pid-allow` helper; it is not a launch mechanism for ordinary
  home-screen launches.
- The `Claude-*.ips` reports were produced by the frida crash handler
  (`.forced-by-frida` suffix), and older files were rotated during the runs.
- `/var/jb/tmp/ordtest` on the device was removed after collecting these
  results.

## Automated carrier generation (`auto-carriers.py`)

`launchpatch` rewrites `LC_LOAD_DYLIB` paths of a suspended Claude to
carriers under `/var/jb/tmp/np` (`OMNIKIT_PATHPAIRS="old=>new;...";`). Each
carrier re-exports the SDK iPhoneOS16.5 TBD of the real framework and adds a
zero data stub per missing symbol. `auto-carriers.py` derives the missing set
per library from `llvm-objdump --macho --dyld-info $MAIN` against the SDK
TBD symbols, then builds, signs and pushes one carrier per library.

```
# one-shot analysis of which per-library symbols the SDK 16.5 TBD lacks
python3 auto-carriers.py analyze [--binary /tmp/claude-main]

# build + push a single carrier for one library
python3 auto-carriers.py build WidgetKit --out /tmp/out --push

# build + push every library that has missing symbols (prebuilt 5 excluded)
python3 auto-carriers.py all --push [--apply]       # --apply also runs launchpatch

# run launchpatch with the prebuilt + currently-present carriers only
python3 auto-carriers.py run

# iterate: run, read the next dyld Symbol-not-found, build that carrier, repeat
python3 auto-carriers.py next --push
```

Libraries with no SDK 16.5 TBD (e.g. `libswiftXPC`, `Symbols.framework`) are
built as standalone stub carriers (no `-reexport_library`); this satisfies
dyld because their missing set is exactly Claude's whole import set. The
libraries replaced by the `/var/jb/tmp/oth` adapters (Observation,
Synchronization, errno/signal/stdio) never reach the missing set.

### Result on this device (Claude build 47469503860)

From the post-lp3 start (AppIntents already covered), `next` carried these
libraries in dyld order: WidgetKit, CoreGraphics, Vision, Charts, HealthKit,
AuthenticationServices, UIKit, DeveloperToolsSupport, _AVKit_SwiftUI,
CryptoKit, Accessibility, PhotosUI, Network, libswiftDispatch,
_StoreKit_SwiftUI, libswiftXPC (standalone no-tbd), StoreKit, AVFAudio,
AVFoundation, ActivityKit, PencilKit, _AppIntents_SwiftUI,
_AuthenticationServices_SwiftUI, libswift_StringProcessing, libswiftWebKit.
That is 25 new carriers on top of the 5 prebuilt (`libSwiftUIc`, `libConc`,
`libFdn`, `libCore`, `libAI`). Only libswiftXPC lacked an SDK 16.5 TBD and was
built standalone; the other 24 re-export their SDK TBD.

dyld then **passed every bind** (43 loaded images) and Claude ran its
initializer chain, then died with `signal 11` (SIGSEGV, `KERN_INVALID_ADDRESS
at 0x0`) inside `libobjc` `readClass(objc_class*, bool, bool)` (via
`map_images_nolock` -> `_objc_init` during `libSystem_initializer`), report
`Claude-2026-12-19-221656.ips.forced-by-frida`. The zero data stubs for ObjC
class symbols (`_OBJC_CLASS_$_...`, e.g. `_OBJC_CLASS_$_AVAudioApplication`,
`_OBJC_CLASS_$_AVCaptureDeviceRotationCoordinator`, plus the many
`_OBJC_CLASS_$_NS*` class stubs in the Foundation/UIKit/CoreFoundation
carriers) are not valid ObjC class structures, so the runtime reads a null
class pointer. This is the expected "dyld passes, code later crashes on a
zero stub" outcome; making those symbols real classes needs real class
metadata, not loader stubs.

### `launchpatch.c` change

`launchpatch.c` originally copied `OMNIKIT_PATHPAIRS` into a 2048-byte stack
buffer; with one pair per framework the list exceeds that and a trailing
path was silently truncated (`/var/jb/tmp/np/liblibDispatchc.dylib` became
`...liblibDispatchc.d`, so dyld could not load the carrier). The PATHPAIRS and
ORDINALPATCHES copies now use `strdup` (the ordinal list stays well within
any cap, and neither token parser needs the fixed cap).
