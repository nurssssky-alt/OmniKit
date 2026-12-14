# OmniKit roadmap (394 items)

Working checklist for the long-running plan agreed with the operator. Each
section maps to the stages of that plan; a section is only ticked when the
evidence exists in the repository. Research results stay in
`docs/research/`, device results in `docs/research/device/`, and this file
only tracks progress. Update it in the same commit as the work it records.

## 0. Baseline and freeze

- [x] Local `main` at `feb8937`, clean, pushed to `origin/main`.
- [x] `onChange` comparator now compares delivery render offsets; a provider
  delivering the right pairs in the wrong render pass is rejected.
- [x] `packages/onchange-*` traces re-checked against the frozen Apple
  baseline with the stricter comparator.
- [ ] Adapter catalog refreshed against current module contents.
- [ ] Reader-facing index updated with the current device results.

## 1. Claude incompatibility map

- [x] Bundle inventory, import survey and path survey exist under
  `docs/research/claude-*`, recorded for build `47469503860`.
- [ ] One consolidated machine-readable registry: image, library, symbol,
  required/weak, iOS 16 availability, OmniKit owner, evidence stage.
- [ ] Registry distinguishes `missing image`, `missing strong symbol`,
  `binding target` and `behavior` failures.

## 2. iOS 16/17/18 comparison

- [x] One source, three deployment targets: iOS 16 ran on device, iOS 17 and
  18 stopped on `swift_getTypeByMangledNameInContext2`.
- [x] `swift_getTypeByMangledNameInContext` → `...InContext2` at 16→17 and
  `__StaticArrayStorage` / `__swiftImmortalRefCount` at 17→18 recorded.
- [ ] Optimized vs `-Onone` comparison for the same client.

## 3. Binding architecture (P0 gate)

- [x] Provider selection must be proven on owned fixtures; equals
  `tools/research/swift-metadata-probe/test-system-bind-device.sh`, which
  fails with a system-bound import even with the adapter inserted.
- [ ] `OmniLink` fixture matrix A–E (system-only, failing, explicit, selected,
  wrong-provider).
- [ ] Decision record: supported route for an already-linked third-party app
  or an explicit platform limitation.

## 4-21. Adapters, tests, tooling

Tracked per module in each `Tweaks/Compatibility/<Module>/README.md` and
`tools/research/<probe>/README.md`; the roadmap does not duplicate them.

## 22. Agents

- [x] All roles pinned to `апиндекс/DeepSeek V4.1 Flash`; V4 Pro removed from
  `subagents.agentOverrides` and from `modelScope.allow`.

## 23-25. Claude trials, release

Blocked until section 3 has a decision. No Claude launch, package install or
device configuration change is performed as part of roadmap throughput.
