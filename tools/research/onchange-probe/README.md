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

The downloaded device binary SHA-256 was `ad79a22f692fbd2dac348c8e96cbba9676ea36ea7d93f5bf2df5bbfed757de8a` before signing. `LC_BUILD_VERSION` reported iOS, arm64 slice, min 16.0 and SDK 18.5. Undefined imports included SwiftUI onReceive and no onChange.

## Device runs (iPad6,4, iPadOS 16.7.16)

Three fallback runs used the device arm64 executable from the same CI 49139524320 build. The first run launched the app by tapping its icon and its PID 53539 was confirmed with `ps` in the session; the other two were cold launches through `uiopen`, each with a changed process PID and a fresh trace file mtime. `Documents/trace.json` was copied over SSH after each run; no dynamic instrumentation and no Frida attach were used. PIDs are session observations and are not fields in the trace.

Local copies of the exported traces, outside Git, are `packages/onchange-device-16.7.16/manual.json` (53539), `run-53563.json` (53563) and `run-53579.json` (53579). Every trace reports `completed: true`, schema 1, matrix 1, reference `OmniKit.TwoValueOnChange` and host `Version 16.7.16 (Build 20H392)`.

Comparator result, run from this directory against the frozen Apple reference:

```sh
python3 compare.py apple-18.5.json /path/to/manual.json
```

| Trace | SHA-256 of exported file | Steps | Callback pairs | Weak samples | Result |
| --- | --- | --- | --- | --- | --- |
| `manual.json` (53539) | `bb576e122138e5e8600d09e32ef6d9d006e051b7cc2ed2733c9bd9d612b45e93` | 23/23 | matched | true, false, false, true, true | PASS |
| `run-53563.json` (53563) | `efd50c224a0fb856e605045f19c4402d2fde90eac9690175aff2fb23d13d12de` | 23/23 | matched | true, false, false, true, true | PASS |
| `run-53579.json` (53579) | `bb576e122138e5e8600d09e32ef6d9d006e051b7cc2ed2733c9bd9d612b45e93` | 23/23 | matched | true, false, false, true, true | PASS |

All three traces carry the same 14 callbacks, the same 3 frames per step, and the same weak lifetime sequence as the Apple 18.5 reference. Excluding render-boundary data, the traces also agree on ignored-field delivery (no callback, new old value follows) and on initial delivery for `initial: true` including the observed optional nil. `run-53579.json` is byte-identical to `manual.json`.

The only non-identical value was the custom-equality counter in one trace: the `customEquatable/appear` step reported 2 comparisons in `run-53563.json` and 0 in the other two. Equality counts are diagnostics outside the comparator contract, so this does not change the result, but it does show that the number and timing of comparator calls is not fixed even between runs of the same binary and OS.

## Evidence limits

This run used the fallback modifier compiled into a standalone app. The app's own call sites invoke it statically; these traces show that the fallback delivers the same ordered old/new pairs and weak lifetime on iPadOS 16.7.16 as Apple's modifier did on the 18.5 simulator, including cold launches from the Home Screen path.

No third-party binding change, binary replacement for SwiftUI's opaque return descriptor, or compatibility with already linked third-party clients is demonstrated. Symbols ABI entry sites that already import SwiftUI `onChange(of:initial:)` and the `FQOMQ` opaque descriptor cannot be satisfied by this app-level modifier, and their missing imports were not exercised. `compare.py` checks the trace schema, render interval, custom-equality evidence, ordered pairs and weak samples; it does not prove equivalence under reentrant actions, navigation, arbitrary scheduling, or memory-leak freedom, and it does not establish what SwiftUI internals delivered the values. Only one device model, one OS build and one executable were used, and PID/mtime observations for the three runs are session logs rather than trace content.

## Device gate

The fallback output includes an unsigned `ChangeProbe.app` targeting arm64 iPadOS 16.0. Preserve executable permissions when preparing the downloaded app for signing. Do not install the simulator executable. Before any device trial, check deployment target and imports, arrange valid development signing and provisioning, then use a clean app data container. Export the newly generated completed `Documents/trace.json` and use it as the second argument to `compare.py`. Record OS, build, binary hash and cold launch results separately.
## Manual CI run 50323674927 (onchange_only=true)

On 2026-12-18 the manual `Symbols ABI` workflow ran `onchange_only=true` and
completed successfully on `macos-15` with the iPad simulator `iOS-18-5`. The
artifact `onchange-reference` holds three traces from one job:

| Implementation | Reference string | Callbacks compared |
| --- | --- | --- |
| Native | `onChange(of:initial:)` | apple baseline |
| Inline fallback | `OmniKit.TwoValueOnChange` | apple baseline |
| Separate provider | `ProbeProvider.probeChange` | apple baseline |

`compare.py native fallback provider` printed `PASS: 23 steps matched Apple
callback pairs and weak lifetime`. The provider trace came from
`libProbeProvider.dylib` embedded under `Frameworks`, and its imports.txt shows
no `onChange` or `onReceive` import in the client. This reproduces the earlier
three-device result, now in one clean CI job.

## Separate provider control

`OD_INITIAL=1` with `LD64_LLD` and `OPAQUE_OUT` in [the Linux recipe](../../../docs/research/device/onchange-opaque-2026-12-13.md) also links the full `Reference.swift` UI as an unsigned arm64 executable. `app-bindings` must attribute both `probeChange` and its opaque descriptor to `libProbeProvider`. The output `ChangeProbe.app` bundles the provider under `Frameworks/` and reuses the inline test app ID. The build alone checks linkage. See the [separate provider device results](../../../docs/research/device/onchange-opaque-2026-12-13.md#full-app-with-embedded-provider) for the signed installation and callback checks.

The manual `onchange_only` job adds `simulator.sh OUTPUT provider` after the native and inline fallback controls. It embeds the same provider source as a separate library, logs `ProbeProvider.probeChange`, and checks all three traces with `compare.py NATIVE FALLBACK PROVIDER`. A duplicate inline trace cannot count as a provider run. Earlier device traces and CI 49139524320 cover the inline fallback only. This experiment does not redirect SwiftUI imports or establish binary equivalence with Apple.
