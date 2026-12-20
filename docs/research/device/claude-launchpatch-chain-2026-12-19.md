# Claude launch chain with path-patched identity carriers (2026-12-19)

`tools/research/ordinal-patch-probe/launchpatch.c`: root helper that spawns
Claude `POSIX_SPAWN_START_SUSPENDED`, applies several in-memory patches
(`OMNIKIT_PATHPAIRS="old=>new;..."`, `OMNIKIT_ORDINALPATCHES="symbol=ord;..."`),
resumes.

Carriers built with link-time `-reexport_library` of the SDK 16.5 TBD stub
(install-name of the real system framework → cache image at runtime) and our
stubs added on top, each with its **own path install name** (§ path rewrite):

| Dependency (ordinal) | Carrier | Stubs added |
| --- | --- | --- |
| 66 SwiftUI | `/var/jb/tmp/np/libSwiftUIc.dylib` | 627 unclassified strong |
| 90 libswift_Concurrency | `libConc.dylib` | 80 (missing from 16.5 stub) |
| 11 Foundation | `libFdn.dylib` | 32 Foundation strong |
| 85 libswiftCore | `libCore.dylib` | 41 missing Core + `swift_getExtendedFunctionTypeMetadata`, `swift_willThrowTypedImpl` |

Plus ordinal patch `_$ss20__StaticArrayStorageCN` 85 → 100 (Observation
carrier alias) and the 9 packaged experimental adapters inserted.

## Progression (each run reached dyld's next missing symbol)

1. before carriers: `_$s7SwiftUI19UIViewRepresentableP14_layoutOptions...`
2. +SwiftUI carrier (627 stubs): `_$sScI7FailureScI_s5ErrorTn` (libswift_Concurrency)
3. +Concurrency carrier: `_$s10Foundation19DiscreteFormatStyleMp` (Foundation)
4. +Foundation carrier: `_swift_getExtendedFunctionTypeMetadata` (libswiftCore)
5. +Core carrier: `_$s10AppIntents13OpenURLIntentVMa` (AppIntents.framework)

So the mechanism handles every framework the same way: path-rewrite the
dependency to an own-path carrier that re-exports the system framework and
supplies missing symbols. The remaining work is content (which symbols are
really missing in each of the 70 frameworks) and then behaviour — the stubs
are loader-level placeholders and will crash when actually used.

Logs: crash reports `Claude-2026-12-19-2*.ips.forced-by-frida`; the
launchpatch transcription above was taken from its stdout.

## Automated continuation (2026-12-19)

`tools/research/ordinal-patch-probe/auto-carriers.py` automates the remaining
work. It derives, per dependency, the symbols Claude imports that the SDK 16.5
TBD lacks, builds one path-rewrite carrier per library and extends the
`launchpatch` PATHPAIRS, repeating after each dyld failure. 25 more carriers
(WidgetKit, CoreGraphics, Vision, Charts, HealthKit, AuthenticationServices,
UIKit, DeveloperToolsSupport, _AVKit_SwiftUI, CryptoKit, Accessibility,
PhotosUI, Network, libswiftDispatch, _StoreKit_SwiftUI, libswiftXPC,
StoreKit, AVFAudio, AVFoundation, ActivityKit, PencilKit, _AppIntents_SwiftUI,
_AuthenticationServices_SwiftUI, libswift_StringProcessing, libswiftWebKit)
were added on top of the 5 prebuilt ones (SwiftUI, Concurrency, Foundation,
Core, AppIntents). Only libswiftXPC had no SDK 16.5 TBD and was built
standalone; the rest re-export their SDK TBD.

After all binds resolve, dyld passes and Claude starts its initializers, then
crashes with SIGSEGV at address 0 in `libobjc` `readClass` while mapping ObjC
images, because the zero data stubs for `_OBJC_CLASS_$_...` symbols are not
valid ObjC class structures. See `ordinal-patch-probe/README.md` for the
automation and the crash report name.

## 2026-12-20: TBD objc-classes parsing fix and ObjC root-class stubs

`auto-carriers.py` read only the `symbols:` lists of the TAPI stubs, so the
`objc-classes:` lists were missed: 522 ObjC class symbols were treated as
missing and stubbed as zero data. The ObjC runtime then crashed in
`map_images_nolock` (SIGSEGV at 0). Fix: read `objc-classes:` (each entry
exports `_OBJC_CLASS_$_X` and `_OBJC_METACLASS_$_X`) and `weak-symbols:` too.
After the fix UIKit has 186 missing (was 567), UIKit Overlay classes are no
longer stubbed and many frameworks (QuartzCore, Security, WebKit, Photos,
EventKit, ...) need no carrier at all (0 missing).

Remaining truly missing Objective-C classes (UITab, UIUpdateLink,
UITextSelectionDisplayInteraction, UIUpdateActionPhase, etc.) now get real
empty root classes (`__attribute__((objc_root_class)) @interface X @end
@implementation X @end`) compiled with `-fobjc-runtime=ios-16.0` instead of
zero aliases; the ObjC runtime maps them without crashing at once.

`launchpatch` path-patch capacity: an LC_LOAD_DYLIB only has `cmdsize - 24`
bytes for the new path; `libSystem.B.dylib` (32 bytes) and `libc++.1.dylib`
(24 bytes) needed short aliases `/var/jb/tmp/sys.dylib` and
`/var/jb/tmp/c.dylib`. `patch_path` now silently fails with `ok=0` if the new
path does not fit; check it.

Outcome after the fixes: dyld resolves every bind (56 images), the ordinal
patch is no longer needed (the Core carrier exports the StaticArrayStorage
zero stub), and Claude reaches `map_images_nolock` then dies with SIGBUS
(KERN_PROTECTION_FAILURE at an address inside a carrier page) while the
Objective-C runtime maps images. Crash report
`Claude-2026-12-20-084525.ips.forced-by-frida`. Cause of this SIGBUS is open:
possibly one of the empty root-class stubs (the runtime walks its class_ro),
or the SDK-re-export layout of a carrier. Next: bisect carriers / classes.
