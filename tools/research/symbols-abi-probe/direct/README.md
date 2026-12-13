# Direct OmniKit app

Explicitly linked test app for iPadOS 16 iPad only. The app links against the
experimental `OmniKit.dylib` through a normal dynamic link dependency; the
library is installed separately and is never bundled, spawned or loaded at
runtime by name.

## Optional in-process SDK clients

Use host clang and ld64.lld (tested with LLD 23.1.5) before the legacy Swift
toolchain in PATH. Append the toolchain directory for ldid. With the Direct
library built below, run from this directory:

```sh
bash build.sh /path/to/OmniKit.dylib /tmp/OmniDirect.app /path/to/compat.deb /path/to/sdk-clients
```

Use the static-array-enabled package and matching iOS SDK 18.5 client
artifacts. Run `bash test-integration.sh DIRECT_DYLIB NORMAL_DYLIB DEB SDK_CLIENTS`
for the host build and negative controls. The build renames
only the entry points of temporary copies of arrays.o and stress.o. Both run
once in the UIKit process after the original checks. A failed Swift precondition
can terminate the app: require a fresh `PASS pid=<current PID> clients=arrays,stress`.
The app requires libOmniKitStaticArrays.dylib and libOmniKitSwiftMetadata.dylib
from the package alongside the separate Direct library. Building does not install
these files. This exercises the clients' metadata lookup, not all opaque type APIs.
## Build

In a clean isolated copy of OmniKit, package the library with the direct-test
build flag, a build-time setting that is never a runtime one:

```sh
make package ARCHS=arm64 OMNIKIT_DIRECT_TEST=1
```

Then build the app around the packaged library, naming a fresh output path:

```sh
bash build.sh /path/to/OmniKit.dylib output.app
```

`build.sh` requires `ldid`, and either `THEOS` pointing at a Theos root or `SDK`
pointing at an actual arm64 iPhoneOS 16 SDK. It refuses an existing output path.

An ordinary package lacks `OmniKitDirectCheck` and is rejected by `build.sh`.

### Linux package prerequisites

For the split Theos Swift toolchain, make sure the host Swift driver can find
`libncurses.so.6` (locally supplied via a command-scoped `LD_LIBRARY_PATH`).
Use the iPhone resource directory, not the host Dispatch/CoreFoundation modules:

```sh
make clean package ARCHS=arm64 OMNIKIT_DIRECT_TEST=1 \
  _THEOS_TARGET_SWIFT_RESOURCE_DIR="$THEOS/toolchain/linux/iphone/lib/swift"
```

Use `OMNIKIT_DIRECT_TEST=0` for the negative control. Extract each package
separately with `dpkg-deb -x`; the input is under
`var/jb/Library/MobileSubstrate/DynamicLibraries/OmniKit.dylib`. Do not install
either package for this test.
## Install

Install the app and the library separately. The same experimental
`OmniKit.dylib` must be present at `/var/jb/Library/OmniKit/Direct/OmniKit.dylib`.

## Device evidence
The extended build passed [three cold starts with arrays and stress](../../../../docs/research/device/omnidirect-integrated-2026-12-13.md). The earlier baseline below did not include these clients.

On 2026-12-13 an iPad6,4 running iPadOS 16.7.16 produced two cold launches by
bundle identifier that both passed with matching app PIDs 52025 and 52046. The
test library SHA256 was
`d415be1683f09e050813027e4a92f0904f1168ac72a2ee16d7e14e9a30ba5901`.
The icon sat on home screen page 1, slot 21. These launches make no claim about
tapping or interacting with the app.

## Scope

`OmniKitDirectCheck()` compares `SymbolEffect` values and `ContentTransition`
results within the same process. Nothing is rendered and no launch settings are
required. This is not proof of iOS 18 ABI compatibility or of third-party apps.
