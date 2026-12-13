# Direct OmniKit app

Explicitly linked test app for iPadOS 16 iPad only. The app links against the
experimental `OmniKit.dylib` through a normal dynamic link dependency; the
library is installed separately and is never bundled, spawned or loaded at
runtime by name.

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

## Install

Install the app and the library separately. The same experimental
`OmniKit.dylib` must be present at `/var/jb/Library/OmniKit/Direct/OmniKit.dylib`.

## Device evidence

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
