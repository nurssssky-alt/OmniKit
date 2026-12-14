# Deployment-target matrix (Swift 5.8, iPhoneOS 16.5 SDK)

`build-matrix.sh` cross-compiles one identical source, `matrix.swift`, for
`arm64-apple-ios16.0`, `ios17.0` and `ios18.0`, each at `-Onone` and `-O`,
using the Swift 5.8 cross toolchain in `~/.cache/omnikit-swift/linux/iphone`
and `$HOME/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk`. It records the
undefined Swift runtime imports, `LC_BUILD_VERSION` and sizes in
`summary.json` / `summary.table.txt`. It links nothing, runs nothing and
touches no device.

## What this establishes and what it does not

This is a controlled negative result, recorded so the same question is not
re-measured with the same toolchain.

With Swift 5.8 and the iOS 16.5 SDK, changing only the deployment target
changes `minos` but not the emitted runtime surface: all six configurations
import the same `swift_*` entry points for a given optimization level.

| Configuration | Bytes | Undefined Swift runtime imports |
| --- | ---: | --- |
| ios16.0-Onone / ios17.0-Onone / ios18.0-Onone | 26,200 each | same 4 names |
| ios16.0-O / ios17.0-O / ios18.0-O | 16,744 each | same 5 names |

Therefore the previously recorded differences (`getTypeByMangledNameInContext`
→ `…InContext2` at 16→17, `__StaticArrayStorage` and
`__swiftImmortalRefCount` at 17→18) are **not** plain deployment-target
effects. They require a newer compiler or SDK, or source that uses newer API.
Reproducing them needs Swift 6 with a modern SDK (macOS runner / GitHub
Actions), not this toolchain.

An earlier revision of `matrix.swift` was deliberately shaped as a many-case
enum plus a large enum-array literal, guessing that Swift 6 would lower it to
`__StaticArrayStorage`. That guess was not confirmed and the source has been
replaced with a string-literal array that compiles and measures cleanly.

## Reproduction

```sh
LD_LIBRARY_PATH=$HOME/.cache/omnikit-swift/lib \
SWIFTC=$HOME/.cache/omnikit-swift/linux/iphone/bin/swiftc \
  bash tools/research/deployment-matrix/build-matrix.sh "$(mktemp -d)"
```

`out/` and `out2/` are local build directories and stay untracked.

## Next measurement

Run the same source through Xcode 16.4 Swift 6 with the iPhoneOS 18.5 SDK on
the manual GitHub Actions workflow, with deployment targets 16.0, 17.0 and
18.0 at `-Onone` and `-O`, and compare the object imports with the table
above. Only a result from that run can attribute the newer imports to the
compiler or SDK.
