# Foundation format style family probe (research only)

Claude 1.261204.19 has 24 strong imports in the `Foundation.Format` family
(`docs/research/claude-requirements.json`): `DiscreteFormatStyle` protocol,
`AnchoredRelativeFormatStyle`, `Date.FormatStyle.Attributed` and related
`DiscreteFormatStyle` method dispatch thunks/descriptors
(`$s10Foundation19DiscreteFormatStyleMp`, `...PTj`, `...PTq`, ...).

State on the iPhoneOS 16.5 SDK (checked 2026-12-19):

- the SDK has no `Foundation.swiftmodule/arm64-apple-ios.swiftinterface`
  (only a 35-line `_System_Foundation.swiftmodule` shim), so this check is
  not a pure interface comparison;
- `libswiftFoundation.tbd` of the SDK (323 KB) contains **0** occurrences of
  `DiscreteFormatStyle` or `AnchoredRelativeFormatStyle`, and 0 of
  `Date.FormatStyle` constructors; the stub only re-exports
  `Foundation.framework/Foundation`;
- whole-SDK grep for `DiscreteFormatStyle` returns nothing.

`DiscreteFormatStyle` and `AnchoredRelativeFormatStyle` were introduced with
Swift Foundation 5.9 (iOS 17). Their witness tables and protocol method
descriptors cannot be produced by the Swift 5.8 compiler; the type would
have to be re-authored from the newer open-source Foundation and ABI-matched.

Availability on the device was not re-measured in this session (no Frida on
the host); the earlier survey already classified these as missing strong
symbols. Not implemented; tracked as research only.
