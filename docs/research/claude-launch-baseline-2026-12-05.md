# Claude launch baseline, 2026-12-05

## Foreground launch, 2026-12-13

After the [owned deployment controls](../../tools/research/symbols-abi-probe/README.md#deployment-comparison-2026-12-13)
passed, one programmatic launch request for Claude 1.261204.19 produced
two reports at the same second. Both recorded DYLD code 1 for the missing
Symbols framework. This run did not reach SwiftCore binding or test the
adapter inside Claude. No package was installed.

At 16:51:05 on the device, a repeat launch reproduced the same error.
The installed package `0.0.1-34+debug` listed only OmniKit, OmniKitStore
and OmniKitInstaller dylibs. Its main filter selected Preferences.
The package path for libOmniKitSymbols was absent on disk. The crash
report listed the system framework and Cryptex paths and reported no
matching image in the dyld cache. The artifact from run 48991536736
contains `var/jb/Library/OmniKit/libOmniKitSymbols.dylib`. That location
was outside the paths reported for this launch. Installing the artifact
alone has no demonstrated effect on the app's recorded dependency.

## Packaged metadata control, 2026-12-12

The arm64 libraries-only package `0.0.1-19+debug` with SHA-256
`bf1eacb6a9974b232337de819e2d63529371f49b31379d6780c898e6988a8bf7`
was extracted to a temporary directory for owned client tests on iPad6,4
running iPadOS 16.7.16. No package was installed. Five SDK clients passed
after linking the separate metadata library instead of embedding the
research helper in their executables. Additional tests checked all five
new entry points against the older runtime providers and compared selected
metadata and conformance results. These controls cover only the explicitly
linked clients and tested inputs.

The extended array client passed conditional and unconditional Foundation
bridge checks. These results do not prove compatibility for arbitrary values
or redirect existing application imports.

The same array source was compiled and linked by Xcode using the iOS 18.5
SDK with three deployment targets. After signing temporary copies of these
owned clients for the test device, the iOS 16 target passed. The iOS 17 and
18 targets both exited in dyld with
`swift_getTypeByMangledNameInContext2` missing from system SwiftCore. The
test does not establish the order of all other missing symbols.

A subsequent `uiopen --bundleid` request for Claude 1.261204.19 produced a
new foreground crash report with DYLD code 1 and missing Symbols.framework.
The installed OmniKit version was `0.0.1-34+debug`. This was a programmatic
launch and did not verify a home-screen tap. SpringBoard retained PID 36655.

## Device crash report, 2026-12-09

On 2026-12-12, a read-only inspection of the existing device crash report `Claude-2026-12-09-225815.ips` found that Claude `1.261204.19` (build `47469503860`) exited during launch on iPadOS 16.7.16 with `SIGABRT`, DYLD termination code 1, and `Library missing`. The reported missing image is `/System/Library/Frameworks/Symbols.framework/Symbols`; dyld did not find it on disk or in the shared cache. The report lists launchd as parent and says termination occurred at launch. It does not establish whether the user tapped the icon, whether an environment override was present, or what happens after that framework is supplied. The report was read in place and is not included in the repository.

On iPadOS 16.7.16, Claude `1.261204.19` (build `47469503860`) had previously installed successfully. At 22:31:05, a `uiopen --bundleid` request caused SpringBoard to submit a launch request. RunningBoard reported termination of PID 17306 immediately afterward, and Launch Services reported `FBSOpenApplicationServiceErrorDomain` code 3 (`ProcessExited`). The available log did not identify a missing library or symbol. This was a programmatic launch, not an observed home-screen tap.

A separate Frida spawn returned PID 17361, but attaching before resume failed with `NotSupportedError`, reporting a crash in dyld during suspended-process initialization with codes `0x6000000, 0x0`. This is evidence about that Frida launch route, not a crash report for the normal launch or identification of its missing dependency.

Static inventory identifies multiple missing strong dependencies for this build, including Symbols, Observation and Synchronization. Their order and individual responsibility for the normal launch failure remain unverified. No app data or signed app files were changed.

## Frida launch with temporary test libraries

Frida 17.24.3 spawned the installed build with its standard-error stream captured. Without overrides, dyld reported that `/System/Library/Frameworks/Symbols.framework/Symbols` could not be loaded. A second spawn supplied a temporary research-only Symbols framework via `DYLD_FRAMEWORK_PATH`; dyld then reported missing `/usr/lib/swift/libswiftObservation.dylib`. A third spawn also supplied the existing experimental Observation library via `DYLD_LIBRARY_PATH`; dyld next reported missing `/usr/lib/swift/libswiftSynchronization.dylib`.

The Symbols fixture only reproduces some exported names and does not implement Symbols behavior. Observation is an experimental build with limited tests. These observations establish the ordered library lookup failures for these Frida launch attempts, not successful symbol binding, app initialization, or behavior. The normal home-screen route remains unverified. The static Synchronization inventory lists eight strong imports in the main executable, including generic metadata and protocol requirements; an empty stub would not implement their ABI.

With the experimental Synchronization name fixture added, the next Frida-spawn lookup failure was `libswift_errno.dylib`. After supplying the experimental errno, signal and stdio re-export libraries, dyld advanced to an unresolved symbol bound to system libswiftCore: `_$ss20__StaticArrayStorageCN`, demangled as type metadata for `Swift.__StaticArrayStorage`. This is the first reported binding failure under these specific temporary overrides. It does not show that the supplied libraries are behaviorally compatible or that Claude reached its entry point. The signed app was not modified.

## Selected import lookup, 2026-12-06

The installed protected main executable's SHA-256 matched the existing inventory. A read-only bind-table comparison against the named images in the running iPad appstored process found 32 unresolved strong names in Foundation, 186 in UIKit, 627 in SwiftUI, and 36 in libswiftCore; weak-only names are recorded separately. The [full report](claude-ios16-imports-2026-12-06.json) includes the four library lookups and executable hash. These counts do not establish actual dyld binding, execution order, all dependency coverage, or independently missing functionality: some names can be available in another image or depend on process environment. The libswiftCore set includes static array metadata, several pre-specialized array functions, RangeSet metadata and methods, and new runtime entry points.

## Follow-up with Cell metadata experiment, 2026-12-07

The installed Claude bundle was launched through Frida with temporary research-only framework/library search paths and the experimental metadata adapter inserted; the installed executable was not modified. The first attempt reported missing `libswift_stdio.dylib`. After adding the previously built stdio and signal re-export test images to the temporary library directory, dyld reported `_$ss20__StaticArrayStorageCN` missing from `/usr/lib/swift/libswiftCore.dylib`; the process did not remain running. This repeats the earlier blocker with the newer Cell fallback present and does not establish that the fallback was called, that the placeholder frameworks are behaviorally correct, or that a normal icon launch would have the same ordering. It confirms the test did not reach Claude's entry point. The test spawned only the installed bundle and did not change its signed files.

## Packaged Observation control, 2026-12-07

The installed Claude build was spawned suspended with temporary, directly inserted research-only Symbols and Synchronization fixtures, the three packaged Swift Darwin re-exports, and `libswiftObservation` from experimental package `0.0.1-36+debug`. The loader again reported `_$ss20__StaticArrayStorageCN` missing from the system `libswiftCore`; attachment failed during dyld initialization and the application was not resumed. The temporary files were removed. The installed app and its signature were not changed. This does not prove that the substituted libraries are ABI-compatible or that Claude can run after resolving this symbol.

## Observation export coverage, 2026-12-08

The installed Claude main executable was copied read-only and its SHA-256 matched the earlier inventory. An arm64 bind-name comparison against the Observation library extracted from experimental package `0.0.1-38+debug` found all nine strong imported names among its exports. Eight additional names, all reported as weak-only imports, were absent; they belong to the async `Observation.Observations` sequence and its iterator. The [coverage report](claude-observation-coverage-2026-12-08.json) records the exact names and both hashes. A weak import is not by itself a launch blocker, but this comparison does not establish whether Claude guards or invokes these APIs, or whether the existing exports have compatible ABI or behavior. It covers the main executable only, not nested images.

The three Swift Darwin libraries from the same package passed `tests/swift-darwin/test-packaged-device.sh` on the iPad for its owned command-line fixture. The test re-signs only its own client copies, not Claude. This does not resolve Claude's `libswiftCore` binding failure or prove application launch.

## Live chained-import and Core-provider probe, 2026-12-12

Read-only parsing of the installed main executable's chained-fixup payload confirmed 10,883 import records (format 1, uncompressed names). Its direct `Symbols.framework/Symbols` ordinal has 16 strong imports; `libswiftObservation` has nine strong and eight weak-only imports; `libswiftSynchronization` has eight strong imports. The complete `Symbols` set is:

```text
_$s7Symbols19ReplaceSymbolEffectV05MagicB0VMa
_$s7Symbols21AutomaticSymbolEffectVMa
_$s7Symbols19ReplaceSymbolEffectVMa
_$s7Symbols19SymbolEffectOptionsVMa
_$s7Symbols19ReplaceSymbolEffectV05MagicB0VAA0cD0AAMc
_$s7Symbols21AutomaticSymbolEffectVAA0cD0AAMc
_$s7Symbols19ReplaceSymbolEffectVMn
_$s7Symbols19ReplaceSymbolEffectVAA0cD0AAMc
_$s7Symbols19ReplaceSymbolEffectV05wholeC0ACvg
_$s7Symbols19ReplaceSymbolEffectV4upUpACvgZ
_$s7Symbols19ReplaceSymbolEffectV5magic8fallbackAC05MagicB0VAC_tF
_$s7Symbols19ReplaceSymbolEffectV5offUpACvgZ
_$s7Symbols19ReplaceSymbolEffectV6downUpACvgZ
_$s7Symbols19ReplaceSymbolEffectVACycfC
_$s7Symbols19SymbolEffectOptionsV7defaultACvgZ
_$s7Symbols21AutomaticSymbolEffectVACycfC
```

An owned arm64 command-line fixture established that a direct `DYLD_INSERT_LIBRARIES` image with install name `/usr/lib/swift/libswiftCore.dylib` can satisfy a missing strong import assigned to that provider ordinal. Without it, dyld reports `_$ss20__StaticArrayStorageCN` missing from the system Core; with it, the fixture resolves the marker. This proves provider substitution for the isolated fixture, not a compatible SwiftCore implementation.

The system `libswiftCore` is only in the iPad's split dyld shared cache, not present as a filesystem dylib. A test proxy that re-exported a symlink therefore failed. The cache's actual Core was extracted read-only to a temporary host directory and confirmed as iOS 16.7 / Swift ABI 5.8.2 with 13,964 exported symbols. Re-exporting that extracted image by an alias path then failed in the disposable fixture: dyld could not reserve the extracted image's roughly 2.45 GB shared-cache address span (`vm_allocate(size=0x92E08000)`, result 3). The app, system library cache and installed tweak were not modified. The test artifacts were kept under `/var/jb/tmp` and removed after the probe.

This narrows the next loader task: the compatibility provider must add newer SwiftCore exports while retaining the iOS 16 implementation through a loadable, compact image, or prove another provider-retargeting route. A same-name stub that replaces the entire SwiftCore image is not safe. The installed OmniKit package remains `0.0.1-34+debug`; its normal filter targets only Preferences and the experimental SpringBoard early-launch hook remains excluded. No Claude launch was attempted in this probe.

## Symbols adapter implementation, 2026-12-12

Added an opt-in `Tweaks/Compatibility/Symbols` module with the exact 16 strong Symbols names parsed from Claude's main executable. A local arm64/iOS 15-targeted build against the iPhoneOS 16.5 SDK exported all 16 names and recorded the expected `Symbols.framework/Symbols` install name. The EarlyLaunch selector can include the Symbols, Observation and Synchronization libraries for `com.anthropic.claude` only when Claude is explicitly listed and those system images are absent. Experimental builds include these adapters; normal packages still omit them. The first Linux build could not compile the Swift 6 Synchronization declarations and skipped that library; the Swift 5.8 metadata fallback and its limits are described in the follow-up section below. This is export and build progress only: no app launch, animation behavior or SwiftUI integration has been verified, and the SwiftCore `__StaticArrayStorage` binding remains a launch blocker.

## Swift 5.8 Synchronization metadata fallback, 2026-12-12

The Linux Theos host now builds an experimental Swift 5.8 fallback for the nominal `Mutex`, `_Cell`, `Atomic` and `AtomicRepresentable` metadata rather than omitting the Synchronization image. It models their stored-field layouts for copyable values and aliases the consuming decode requirement's observed Swift 6 symbol name to the Swift 5.8 owned-value thunk. A clean arm64/arm64e package build succeeded and static export comparison matched all eight strong Synchronization imports in Claude's main image. This fallback does not encode noncopyable constraints or establish correct lifetime, layout, lock, atomic, or runtime lookup behavior. It has not been installed or loaded into Claude. The recorded `libswiftCore` `__StaticArrayStorage` import remains unresolved.

The iPad's temporary research artifacts under its jailbreak `/tmp` were removed on 2026-12-12 after the device logs were inspected. The installed OmniKit package was not changed, and no new Claude launch was attempted.
