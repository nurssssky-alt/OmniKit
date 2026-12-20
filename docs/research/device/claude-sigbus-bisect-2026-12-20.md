# SIGBUS bisect in the launchpatch carrier chain (2026-12-20)

Device: iPad6,4 / iPadOS 16.7.16 (20H392), ssh `ipad` (root). Source:
`tools/research/ordinal-patch-probe/launchpatch.c` (+ `auto-carriers.py`).
Binary: `/var/containers/Bundle/Application/DF775A91-E862-4A80-8C4A-FC4DFBEFBDAE/Claude.app/Claude`
(build 47469503860). Subcache analysis host-side against the device dyld
shared cache.

## Symptom reproduced

With the current 39 path-pairs in `/var/jb/tmp/pairs.txt` and the 9 packaged
adapters in `DYLD_INSERT_LIBRARIES`, every `launchpatch` run passes all 56
binds, reaches libobjc `_objc_init`, then dies with **SIGBUS
KERN_PROTECTION_FAILURE**. Crash report
`Claude-2026-12-20-101457.ips.forced-by-frida`:

```
exception: EXC_BAD_ACCESS SIGBUS
  subtype: KERN_PROTECTION_FAILURE at 0x0000000105067820
faulting thread 0:
  libobjc.A.dylib  map_images_nolock +4748   (imageOffset 0xd004)
  libobjc.A.dylib  map_images       +120
  dyld  setObjCNotifiers block ... +612
  dyld  withLoadersReadLock         +60
  dyld  _dyld_objc_register_callbacks ...
  libobjc.A.dylib  _objc_init        +596
  libdispatch     _os_object_init
  libSystem.B.dylib libSystem_initializer
```

`vmRegionInfo`: the faulting write `0x105067820` is the **first byte of
Claude's own `__objc_protorefs`** (`0x10499b820` at CS slide +0x6cc000), whose
page is mapped `__DATA_CONST  r--/rw-` (current `r--`, max `rw-`).

## Root cause (host-side disassembly)

libobjc was extracted from the device dyld shared cache (`dyld_shared_cache_arm64.01`,
image addr `0x1800b0000`, __TEXT fileoff `0x58000`). The exact crash
instruction is in `map_images_nolock`'s protocol remap loop
(`remapProtocolList` path):

```
1800bcff8  ldr x9, [x27, x25, lsl #3]   ; old protorefs[i]
1800bcffc  cmp x9, x8
1800bd000  b.eq  skip
1800bd004  str x8, [x27, x25, lsl #3]   ; <-- crash, protorefs[i] = remapped
```

`x27` is the `__objc_protorefs` array, `x25=0` the index. Because the loop
is at `x25==0` and the page is already `r--`, the store SIGBUSes. The
preceding branch `tst w9, w8; b.ne skip` is the "already fixed up" test;
protorefs[0] is **not** marked fixed-up here, so libobjc calls its remap
routine and writes the (possibly changed) protocol pointer back into the
array.

So the fault is a write-back into Claude's own read-protected `__DATA_CONST`
protocol-reference array during image mapping. It is not a carrier page
write and not inside any `/var/jb/tmp/np` symbol.

## Bisect results (each line = a full launchpatch run)

Harness: `OMNIKIT_PATHPAIRS` limited to a subset of the 39 pairs; outcome
classified as `bus` (signal 10), `missing:<sym>` (signal 6, dyld
Symbol-not-found = did **not** reach libobjc), `segv`, `exit0`.

1. **Baseline (all 39 pairs + 9 inserts):** `bus` (signal 10). Reproduces.

2. **Drop all 9 DYLD_INSERT_LIBRARIES adapters** (no packaged
   libswiftObservation/Synchronization/errno/signal/stdio or OmniKit libs):
   still `bus`. The 9 insert libs are **not** the culprit.

3. **Drop the 5 ObjC-class-carriers' root-class stubs** by rebuilding
   variants with zero-stub aliases for every symbol (no
   `__attribute__((objc_root_class))` classes): UIKit, AVFAudio,
   AVFoundation, PencilKit, AuthenticationServices swapped to
   `/var/jb/tmp/np-test/lib*V.dylib` (rebuild via a variant of
   `auto-carriers.py build_carrier`, pushed to `/var/jb/tmp/np-test`), all at
   once **and** each individually: still `bus`. The ObjC root-class dummies
   are **not** the culprit.

4. **Every single carrier removal** (39 runs, one removed per run): any
   removal of the 30 carriers below yields `missing:<symbol>` (earlier dyld
   failure), any removal of the other 9 (libCoreFoundationc, libSymbols,
   sys.dylib, c.dylib, liblibObservationc, liblibSynchronizationc,
   liblib_errnoc, liblib_signalc, liblib_stdioc) still yields `bus`.

5. **Minimal set that still reaches map_images_nolock SIGBUS = the 30
   carriers** that every removal breaks binds on (drop the 9 optional ones):

```
libAI libConc libCore libFdn libSwiftUIc
libAVFAudioc libAVFoundationc libAccessibilityc libActivityKitc libAuthenticationServicesc
libChartsc libCoreGraphicsc libCryptoKitc libDeveloperToolsSupportc libHealthKitc
libNetworkc libPencilKitc libPhotosUIc libStoreKitc libUIKitc
libVisionc libWidgetKitc lib_AVKit_SwiftUIc lib_AppIntents_SwiftUIc lib_AuthenticationServices_SwiftUIc
lib_StoreKit_SwiftUIc liblibDispatchc liblibWebKitc liblibXPCc liblib_StringProcessingc
```

(optional/droppable: libCoreFoundationc, libSymbolsc, sys.dylib, c.dylib,
liblibObservationc, liblibSynchronizationc, liblib_errnoc, liblib_signalc,
liblib_stdioc).

## Conclusion

- **There is no single culprit carrier or insert library.** The SIGBUS is
  the *inherent outcome* of the whole carrier chain working as designed:
  dyld resolves every bind, then libobjc's `map_images_nolock` protocol
  remap wants to write back into Claude's own `__objc_protorefs`, and that
  `__DATA_CONST` page is already read-protected at that point.
- **Removing a specific ObjC-class-carrying carrier** (UIKit/AVFoundation/
  AVFAudio/PencilKit/AuthenticationServices, or the root-class dummies) does
  **not** turn the SIGBUS into a dyld missing-symbol error by itself —
  instead it converts to `missing:_$s...` (a Swift symbol from the same
  carrier) or, for the 5 root-class dummies swapped to zero stubs, keeps the
  SIGBUS. Only removing a carrier outright stops the SIGBUS, and that is by
  failing dyld earlier on that carrier's *Swift* stubs.
- The earlier SIGSEGV-in-readClass stage (2026-12-19) and the current
  SIGBUS differ in *which* of Claude's protocols is seen as not-fixed-up;
  the fix that made the ObjC class names real root classes (and removed the
  ObjC-class zero stubs) is what moved the failure from `readClass` to the
  `__objc_protorefs` write-back. The write-back itself is the objc runtime
  reversing dyld's read-only data-const along the remap path.

### Notes
- Bisect harness lives at `/tmp/bisect_lib.py` and `/tmp/build_variant.py`
  (scratch, not committed). No tracked tree changes made.
- Only `/var/jb/tmp` (scratch) was touched on the device, per scope:
  `/var/jb/tmp/np-test/*` holds the rebuilt no-ObjC variants; `/var/jb/tmp/np`,
  `/var/jb/tmp/pairs.txt`, `/var/jb/Library/OmniKit` and `/var/containers`
  were left unchanged. Nothing was committed.
- The dev-side `/tmp/cache/dyld_shared_cache_arm64*` subcaches were pulled
  off the device for libobjc disassembly; not part of the repo.
## Exact commands

```sh
# baseline run (39 pairs + 9 inserts); harness in /tmp/bisect_lib.py
python3 -c "import sys; sys.path.insert(0, \"/tmp\"); import bisect_lib as b; print(b.classify(b.run(b.load_pairs())), b.summary(b.run(b.load_pairs())))"

# single-removal bisect of all 39 pairs
python3 -c "import sys; sys.path.insert(0, \"/tmp\"); import bisect_lib as b; pairs = b.load_pairs(); [print(i, n.split(\"/\")[-1], \"->\", b.classify(b.run([p for j, p in enumerate(pairs) if j != i]))) for i, (o, n) in enumerate(pairs)]"

# minimal failing set = all pairs except indices {11,20,28,29,31,32,36,37,38}
python3 -c "import sys; sys.path.insert(0, \"/tmp\"); import bisect_lib as b; pairs = b.load_pairs(); keep = [p for j, p in enumerate(pairs) if j not in {11,20,28,29,31,32,36,37,38}]; print(b.classify(b.run(keep)))"

# rebuild a carrier variant without ObjC root classes (UIKit etc.) into /var/jb/tmp/np-test
python3 /tmp/build_variant.py UIKit no-objc /var/jb/tmp/np-test

# swap variant pairs and rerun
python3 -c "import sys; sys.path.insert(0, \"/tmp\"); import bisect_lib as b; pairs = b.load_pairs(); new = [(o, \"/var/jb/tmp/np-test/libUIKitv.dylib\" if n.endswith(\"libUIKitc.dylib\") else n) for o, n in pairs]; print(b.classify(b.run(new)))"

# crash report reason lines (device)
ssh root@ipad "cat /var/mobile/Library/Logs/CrashReporter/Claude-2026-12-20-101457.ips.forced-by-frida"
```
