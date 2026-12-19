# UIKit traits probe (research only)

Claude 1.261204.19 lists 51 strong UIKit imports in the `UIKit.Traits` family
of `docs/research/claude-requirements.json`. They belong to one API family
introduced in iOS 17: the `UIMutableTraits` protocol (its `layoutDirection`,
`legibilityWeight`, `userInterfaceStyle`, `horizontalSizeClass`,
`preferredContentSizeCategory` and subscripting requirements), the
`UITraitDefinition` protocol, the `UITraitOverrides` struct (`contains`,
`remove`, conformance to `UIMutableTraits`) and the `UITrait*` definition types
(`DisplayScale`, `LayoutDirection`, `ActiveAppearance`, `LegibilityWeight`,
`SceneCaptureState`, `VerticalSizeClass`, `UserInterfaceStyle`,
`HorizontalSizeClass`, `AccessibilityContrast`,
`PreferredContentSizeCategory`). The exact symbol list is the 51 entries of
`UIKit.Traits` in the requirements file.

None of these names exist in the iPhoneOS 16.5 SDK. The 16.5 UIKit Swift
interface declares no `UIMutableTraits`, `UITraitDefinition` or
`UITraitOverrides`, and the 16.5 `UIKit.tbd` stub does not export them. They
are iOS 17+ API, so a client that imports them cannot be linked or run
against 16.5 by any compatibility shim that only forwards to existing 16.5
code.

The other 63 UIKit symbols Claude imports are not missing APIs:
`UIKit.ContentConfiguration` (19), `UIKit.Diffable` (13), `UIKit.ListContent`
(12), `UIKit.Pointer` (9), `UIKit.Menu` (6) and `UIKit.IndexPath` (4) are all
declared in the 16.5 SDK interface. For those, the questions are link binding
(exports in the 16.5 `UIKit` overlay) and per-symbol OS availability, not the
existence of the API.

## Proposed minimal probe (not yet built)

The purpose is to measure the runtime behaviour of the traits family on
16.5, not to add any compatibility code.

- A small owned Swift 6 command-line client (no app, no settings bundle).
- It reads `UITraitCollection.current` defaults and mutates them through
  `UIMutableTraits` (`userInterfaceStyle`, `horizontalSizeClass`, ...),
  declares one custom `UITraitDefinition` type, and exercises
  `UITraitOverrides` `contains` / `remove` on a `UIViewController`.
- Build it twice: once with the iPhoneOS 16.5 SDK and once with a current
  SDK (iOS 18+), and run both on the same device that runs iPadOS 16.7.16
  and a >=18 comparison device, recording printed values.
- Expected result if the family is truly absent on 16.5: no linkable build
  exists against the 16.5 SDK, and a current-SDK build fails at dyld on 16.5
  with missing `libswiftUIKit` symbols; the >=18 run defines the baseline.

## Limits

- The probe is **research only** and must **not** be packaged: no
  `Makefile` staging hook, no `Package.swift` target, no entry in
  `Tweaks/`, and nothing in the normal OmniKit package.
- Availability is taken from the SDK stub and interface; no device run has
  been performed yet, so the iOS 17+ classification is static evidence.
- The 51 symbols are Claude's own list; other apps may import the family
  differently.
- `UIKit` unclassified strong (107 after binding_target split): 70 traits API (iOS 17+), 14 layout/reserved region, 9 corner configuration, 6 other, 3 accessibility, 2 UIUpdateLink, 2 glass effect, 1 UITab. Grouped in `tools/research/uikit-traits-probe/result.txt`.
