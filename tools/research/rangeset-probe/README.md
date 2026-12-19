# RangeSet probe (research only)

`Swift.RangeSet` is thirteen `libswiftCore` strong imports of Claude 1.261204.19
(`family: SwiftCore.RangeSet` in `docs/research/claude-requirements.json`):
`RangeSet.init()`, `init(_: Range)`, `init<S: Sequence where Element == Range>`,
`ranges`, `isEmpty`, `isSubset(of:)`, `subtracting(_:)`, `formUnion(_:)`, type
metadata `VMa`/`VMn`, nested `Ranges` collection metadata and conformance
descriptors (`GSTsMc`, `SlsMc`).

Availability on iPadOS 16.7.16 was measured on device: `dlopen` of system
`libswiftCore.dylib` followed by `dlsym` found **0/13** of the names. The
iPhoneOS 16.5 SDK `Swift.swiftinterface` does not declare the type either.
`RangeSet` was added to the standard library with Swift 6; an iOS 16 runtime
therefore has neither the type nor its metadata.

## Status

Not implemented. Reconstructing the type on Swift 5.8 would require deriving
its layout, the nested `Ranges` collection, and conformance descriptor
addresses that the 5.8 compiler cannot emit; it also appears only in Claude
(1 of 9 surveys). Tracked as a research candidate, not a packaged adapter.
