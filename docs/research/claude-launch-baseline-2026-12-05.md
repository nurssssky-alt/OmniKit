# Claude launch baseline, 2026-12-05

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
