# OmniKit

OmniKit is a rootless jailbreak project for investigating newer iOS app compatibility on older systems.

## Navigation

- [AGENTS.md](AGENTS.md) mandatory rules
- [tests/repository/check_layout.py](tests/repository/check_layout.py) layout check
- [tests/](tests/) repository tests
- [Research index](docs/research/README.md)
- [Direct app](tools/research/symbols-abi-probe/direct/README.md)
- [Five-client runner](tools/research/symbols-abi-probe/home/README.md)

## Project layout

- `Tweaks/Compatibility/` contains the compatibility tweak entry point and its C bridge. Add each production compatibility fix as a separate, clearly named file here. There are currently no production Symbols, Observation or Foundation compatibility implementations.
- `Tweaks/InstallFixes/AppStore/StoreVersion.xm` changes the User-Agent on selected App Store requests.
- `Tweaks/InstallFixes/Installer/MinimumOS.xm` handles the installer's minimum-OS rejection.
- `Tweaks/Settings/` contains the Settings panel.
- `tools/research/` contains diagnostic scripts and experimental probes; these are not packaged compatibility fixes. `tools/vesper/`, when present, is a separate local checkout.
- `docs/research/` contains observations and evidence. `layout/`, `control`, the root `Makefile`, `OmniKit.plist`, and `Package.swift` are build and package configuration.

## Build

With Theos, the configured iOS SDK and Orion installed:

```sh
THEOS=/path/to/theos make package
```

The resulting package is placed in `packages/`. To prepare the optional Swift Package Manager manifest, run `THEOS=/path/to/theos make spm` first. Building a package does not install it on a device.

Installing a newer app and launching it are separate problems. The current install fixes do not supply missing iOS APIs or guarantee that an app will launch.

## Testing iOS 18 compatibility

The [Symbols ABI workflow](https://github.com/nurssssky-alt/OmniKit/actions/workflows/symbols.yml) runs on request. Xcode compiles independent iOS 18 clients. Linux builds the arm64 test libraries with Swift 5.8 and the iOS 16.5 SDK. Use `clients_only` for client objects alone or `static_arrays` to include the experimental storage library in the test package.

- [Symbols and SwiftUI](tools/research/symbols-abi-probe/README.md) cover effect value semantics and native iOS 16 transition fallbacks.
- [Static array storage](tools/research/static-array-probe/README.md#explicitly-linked-arm64-clients) covers compiler-emitted literals and their typed Foundation bridge.

The device tests extract libraries from the package and explicitly link owned clients. They do not install the package, alter App Store apps or enable the SpringBoard hook. Ordinary packages omit these libraries.
