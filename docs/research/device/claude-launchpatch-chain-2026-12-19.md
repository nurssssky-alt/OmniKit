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
