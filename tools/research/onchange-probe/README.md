# Two-value SwiftUI change probe

This standalone iPad app is not part of Theos or the installed tweak. `Reference.swift` mounts actual SwiftUI views. Without compiler flags it uses Apple's two-value modifier. `-D OD_FALLBACK` selects the local `TwoValueOnChange.swift` modifier at compile time, including on newer runtimes. History is scoped to view identity. The outer optional distinguishes the first delivery from an observed optional nil. `Just` can deliver on recomputation; this does not reproduce or guarantee SwiftUI transaction scheduling.

## Reproduction

Run the manual Symbols ABI workflow with `onchange_only=true`. Alternatively use Xcode 16.4 with a shutdown iPad 18.5 simulator, from this directory, with a fresh output directory:

```sh
out=$(mktemp -d)
bash simulator.sh "$out/native" native
bash simulator.sh "$out/fallback" fallback
python3 compare.py "$out/native/trace.json" "$out/fallback/trace.json"
python3 -m unittest discover
```

`apple-18.5.json` is the completed native trace from [49138321307](https://github.com/nurssssky-alt/OmniKit/actions/runs/49138321307), build 22F77. Each mode must reproduce the ordered callback pairs and weak lifetime samples for 23 steps in seven scenarios. Require actual recomputation, callbacks in the current render interval and evidence of custom equality. Exact render counts and equality call counts are diagnostics, not API contracts. The negative tests mutate a copy of the reference; these tests alone do not exercise SwiftUI.

## Observed results

[Run 49139524320](https://github.com/nurssssky-alt/OmniKit/actions/runs/49139524320) at `8919f54` produced both traces on iPad simulator 18.5 (22F77). The stricter local comparator also passed both downloaded traces after review. All 23 steps matched the frozen reference: 14 callbacks (1 countingOff, 2 countingOn, 1 coalesced, 3 optional, 1 custom, 3 identity, 3 removal). The batch delivered 0 to 3 once. Ignored-field changes produced no callback but were present in the subsequent old value. Weak samples were true, false, false, true, true. Custom equality counts differed: original Apple 0/1/1, repeat Apple 0/2/2, fallback 0/1/1. This is not exact internal equivalence.

The downloaded device binary SHA-256 was `ad79a22f692fbd2dac348c8e96cbba9676ea36ea7d93f5bf2df5bbfed757de8a` before signing. `LC_BUILD_VERSION` reported iOS, arm64 slice, min 16.0 and SDK 18.5. Undefined imports included SwiftUI onReceive and no onChange. No physical device launch was performed.
## Device gate

The fallback output includes an unsigned `ChangeProbe.app` targeting arm64 iPadOS 16.0. Preserve executable permissions when preparing the downloaded app for signing. Do not install the simulator executable. Before any device trial, check deployment target and imports, arrange valid development signing and provisioning, then use a clean app data container. Export the newly generated completed `Documents/trace.json` and use it as the second argument to `compare.py`. Record OS, build, binary hash and cold launch results separately.

No third-party binding changes, binary replacement for SwiftUI's opaque return descriptor, or compatibility with already linked clients are demonstrated. Running the fallback on a newer simulator does not prove execution on iPadOS 16, absence of leaks, or equivalence under reentrant actions, navigation and arbitrary scheduling.
