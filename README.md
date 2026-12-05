# OmniKit

OmniKit is a rootless jailbreak project for investigating newer iOS app compatibility on older systems.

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
