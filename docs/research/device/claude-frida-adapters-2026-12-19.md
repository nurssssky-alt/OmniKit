# Claude Frida spawn with packaged adapters (2026-12-19)

Device: iPad6,4, iPadOS 16.7.16 (20H392). Claude 1.261204.19 (build 47469503860).
Installed package `com.nurssssky.omnikit 0.0.1-34+debug` untouched; only
`/var/jb/tmp/omnikit-try` temporary copies of the packaged experimental
libraries from `packages/ci-48991536736/compatibility-libraries/` were used.

## Method

`frida-server` (17.31.1) is already running on the device. Host: a private
Python venv with `frida 17.32.1`, `frida.get_usb_device()` → `spawn(...)`.

## Sequence of results (`DYLD_INSERT_LIBRARIES`, one image at a time)

| Insert | Next dyld failure |
| --- | --- |
| Symbols only | `/usr/lib/swift/libswiftObservation.dylib` missing |
| Symbols + Observation + Synchronization + errno/signal/stdio + SwiftMetadata + StaticArrays + SwiftUI | **`_$ss20__StaticArrayStorageCN` Symbol missing from libswiftCore** (code 4) |

The six originally missing library images are now satisfied by the packaged
adapters; Frida spawn with the full list reaches the known libswiftCore
import failure (`Claude-2026-12-19-194934.ips.forced-by-frida`, termination
`code:4, namespace DYLD, Symbol missing`, `Symbol not found:
_$ss20__StaticArrayStorageCN ... Expected in: system libswiftCore`).

## Additional clever attempts that failed

- **Re-export wrapper named `/usr/lib/swift/libswiftCore.dylib`** (static
  arrays + metadata exports + `LC_REEXPORT_DYLIB` of the system stub): dyld
  treats the inserted image as the owner of the install name and then demands
  every libswiftCore symbol the wrapper itself references (e.g.
  `_$ss28__ContiguousArrayStorageBaseCMn`); re-export does not cover them in
  the inserted namespace. Same failure class as the earlier
  `libswiftCore-insert` experiment (`tools/research/core-insert-probe/`).
- **`__DATA,__interpose` tuple** for a *present* data symbol
  (`$ss19__EmptyArrayStorageCN`): dyld does redirect data reads of an existing
  cache symbol to the inserted image. But `_$ss20__StaticArrayStorageCN` is
  absent from the iOS 16 libswiftCore altogether, so there is nothing to
  interpose to: dyld aborts with `Symbol not found` before interpose matters.

## Reading

The remaining blocker is exactly one symbol bound to the cache libswiftCore
ordinal. Every file-level route tested either requires the complete SwiftCore
ABI (2.3 GiB image / full re-export) or needs the symbol to exist. Next
avenues that do not modify the app: an early-bind time hook inside the target
process that resolves `_$ss20__StaticArrayStorageCN` to the inserted
`libOmniKitStaticArrays.dylib` (requires a debugger or Frida-level entry
before `main`, e.g. `dyld` `__attribute__((constructor))` in an inserted lib
running before the main executable's binds would be too late; or the
`__interpose`-style redirect for an absent symbol via ld's `-interposable` /
`-bind_at_load` — not proven).

## Additional routes tested (2026-12-19, all negative)

- **`DYLD_FORCE_FLAT_NAMESPACE=1`** with the full adapter list: still
  `Symbol not found: _$ss20__StaticArrayStorageCN ... Expected in system
  libswiftCore` — flat lookup does not apply to the cached Core import.
- **`__DATA,__interpose` tuple** whose replacement is our exported metadata
  pointer and replacee is the (absent) symbol from libswiftCore: dyld accepts
  the tuple but the client still fails `Symbol not found` — an absent symbol
  cannot be interposed because there is no bound address to match.
- **Flat namespace** and interpose both verified on owned arm64 clients first
  (interpose does work for a *present* data symbol, `$ss19__EmptyArrayStorageCN`).

## Remaining routes (untested)

- A pre-bind in-memory redirect of the one import (debugger-style
  `Loader::resolveSymbol` edit) — no iOS debugger path available here; Frida
  attaches after dyld bind.
- A complete, compact `libswiftCore.dylib` replacement image (full 13,964
  symbol ABI) — the extracted cache image couldn't be mapped (2.45 GiB).
