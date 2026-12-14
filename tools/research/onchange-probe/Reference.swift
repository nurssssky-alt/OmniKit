// Native iOS 18.5 reference for SwiftUI `onChange(of:initial:)` old/new delivery.
//
// One self-contained probe: a standalone `@main` SwiftUI App that mounts a real
// view in the simulator window, drives a fixed matrix of state changes on the
// main actor after the view appears, one step per group of display frames, and
// writes every delivered callback to `Documents/trace.json` atomically.
//
// Nothing here asserts a platform answer. The trace records the old/new pairs the
// SDK actually delivered, so a compatibility shim can be diffed against it.
//
// iOS 16 sharing: the matrix, the value types, the recorder and the runner use
// only iOS 16 API. The one exception is `View.observedChange` (see "Modifier
// seam"), the single place a later iOS 16 reference build replaces.

import Foundation
import os
import QuartzCore
import SwiftUI
#if OD_PROVIDER
import ProbeProvider
#endif

// MARK: - Trace document

/// One callback the seam delivered.
struct DeliveredObservation: Codable, Equatable {
    let old: String
    let new: String
    /// `body` evaluation whose pass received the callback.
    let render: Int
}

struct StepRecord: Codable, Equatable {
    /// Step name, as listed in `ProbeMatrix`.
    let step: String
    /// Frames allowed before the step was closed.
    let frames: Int
    let observations: [DeliveredObservation]
    /// `body` evaluations of the scenario at close time.
    let renderGenerations: Int
    /// `CustomValue` equality checks at close time.
    let equalityComparisons: Int
    /// Weak object state at close time; `nil` for scenarios without an object.
    let weakObjectAlive: Bool?
}

struct ScenarioRecord: Codable, Equatable {
    let scenario: String
    /// Whether the seam was created with `initial: true`.
    let initial: Bool
    /// Value family the scenario publishes: `int`, `optionalInt` or `custom`.
    let observedKind: String
    /// Scenario keeps an object whose release the trace follows.
    let weakObjectTracked: Bool
    let steps: [StepRecord]
}

struct TraceHost: Codable, Equatable {
    let osVersion: String
    /// `DTSDKName` when the bundle declares it, so the building SDK is visible.
    let sdk: String?
}

struct TraceDocument: Codable, Equatable {
    /// Bumped when this document shape changes.
    let schemaVersion: Int
    /// Bumped when the scenario matrix or step list changes.
    let matrixVersion: Int
    /// Modifier the seam selected.
    let reference: String
    let host: TraceHost
    let scenarios: [ScenarioRecord]
    /// `false` marks a trace written before the matrix finished.
    let completed: Bool
}

enum TraceSchema {
    static let version = 1
    static let matrixVersion = 1
    static let fileName = "trace.json"
}

// MARK: - Values under test

/// Counts `CustomValue` equality checks, so the trace shows whether a delivery
/// was decided by `==` at all.
final class ComparisonTally {
    private(set) var count = 0

    func record() {
        count += 1
    }
}

/// The value a scenario publishes. One enum keeps the shared matrix free of
/// per-scenario view code while staying `Equatable`, which the seam requires.
enum ObservedValue: Equatable {
    case int(Int)
    case optionalInt(Int?)
    case custom(CustomValue)
}

/// Custom `Equatable` where only `tracked` participates: writing a different
/// `ignored` keeps the value equal, so the framework must compare, not diff.
struct CustomValue: Equatable {
    let tracked: Int
    let ignored: Int
    let tally: ComparisonTally

    init(tracked: Int, ignored: Int, tally: ComparisonTally) {
        self.tracked = tracked
        self.ignored = ignored
        self.tally = tally
    }

    static func == (lhs: CustomValue, rhs: CustomValue) -> Bool {
        lhs.tally.record()
        return lhs.tracked == rhs.tracked
    }
}

/// Keys the trace renders values with. Sharing the key space is what lets a
/// step compare what it wrote against what the seam delivered without the probe
/// owning a second model of the value.
enum ObservedValueKey: Hashable {
    case int(Int)
    case optionalInt(Int?)
    case custom(tracked: Int, ignored: Int)

    init(_ value: ObservedValue) {
        switch value {
        case .int(let int):
            self = .int(int)
        case .optionalInt(let optional):
            self = .optionalInt(optional)
        case .custom(let custom):
            self = .custom(tracked: custom.tracked, ignored: custom.ignored)
        }
    }

    /// Stable rendering for the trace; avoids `String(describing:)` drift.
    var traceText: String {
        switch self {
        case .int(let value):
            return "int(\(value))"
        case .optionalInt(let value):
            guard let value else { return "optionalInt(nil)" }
            return "optionalInt(\(value))"
        case .custom(let tracked, let ignored):
            return "custom(tracked: \(tracked), ignored: \(ignored))"
        }
    }
}

/// Object whose release after removal is visible through `WeakReference`.
final class ProbeObject {}

/// Non-owning handle so the trace can report when the observed object died.
final class WeakReference {
    weak var value: ProbeObject?
}

// MARK: - Shared matrix

enum ScenarioKind: String, CaseIterable {
    /// 0 → 1 and 1 → 1 without an initial callback.
    case countingOff
    /// The same two steps with `initial: true`.
    case countingOn
    /// Three synchronous writes funneled through one commit.
    case coalescedChanges
    /// `nil` → `5` → `nil` on an `Int?`.
    case optionalValue
    /// Structurally equal writes of a custom `Equatable`.
    case customEquatable
    /// Re-render with stable identity, then a changed `.id`.
    case stableIdentity
    /// Removal, weak release, and re-insertion.
    case removal

    var initial: Bool {
        switch self {
        case .countingOn, .optionalValue, .stableIdentity, .removal:
            return true
        case .countingOff, .coalescedChanges, .customEquatable:
            return false
        }
    }

    var observedKind: String {
        switch self {
        case .optionalValue:
            return "optionalInt"
        case .customEquatable:
            return "custom"
        default:
            return "int"
        }
    }
}

/// One scripted change to a scenario's state.
enum ProbeAction: Equatable {
    case keep
    case setInt(Int)
    case setOptionalInt(Int?)
    case setCustom(tracked: Int, ignored: Int)
    /// Three synchronous writes in one step; the framework sees one commit.
    case coalescedInts
    /// No value change, but the row re-renders with stable identity.
    case recompute
    /// Replaces the identity of the observed content.
    case newIdentity
    case unmount
    case remount
}

struct PlannedStep: Equatable {
    let name: String
    let action: ProbeAction
}

struct ScenarioPlan: Equatable {
    let kind: ScenarioKind
    let steps: [PlannedStep]
}

enum ProbeMatrix {
    /// Each scenario starts with an `appear` step, which drains whatever the
    /// appearance pass delivered — the only delivery an `initial: true` run can
    /// produce before the first scripted change.
    static let plans: [ScenarioPlan] = [
        ScenarioPlan(kind: .countingOff, steps: [
            PlannedStep(name: "appear", action: .keep),
            PlannedStep(name: "zero-to-one", action: .setInt(1)),
            PlannedStep(name: "one-to-one", action: .setInt(1)),
        ]),
        ScenarioPlan(kind: .countingOn, steps: [
            PlannedStep(name: "appear", action: .keep),
            PlannedStep(name: "zero-to-one", action: .setInt(1)),
            PlannedStep(name: "one-to-one", action: .setInt(1)),
        ]),
        ScenarioPlan(kind: .coalescedChanges, steps: [
            PlannedStep(name: "appear", action: .keep),
            PlannedStep(name: "coalesced", action: .coalescedInts),
        ]),
        ScenarioPlan(kind: .optionalValue, steps: [
            PlannedStep(name: "appear", action: .keep),
            PlannedStep(name: "nil-to-five", action: .setOptionalInt(5)),
            PlannedStep(name: "five-to-nil", action: .setOptionalInt(nil)),
        ]),
        ScenarioPlan(kind: .customEquatable, steps: [
            PlannedStep(name: "appear", action: .keep),
            PlannedStep(name: "ignored-field", action: .setCustom(tracked: 0, ignored: 1)),
            PlannedStep(name: "tracked-field", action: .setCustom(tracked: 2, ignored: 1)),
        ]),
        ScenarioPlan(kind: .stableIdentity, steps: [
            PlannedStep(name: "appear", action: .keep),
            PlannedStep(name: "recompute", action: .recompute),
            PlannedStep(name: "new-identity", action: .newIdentity),
            PlannedStep(name: "value-after-new-identity", action: .setInt(1)),
        ]),
        ScenarioPlan(kind: .removal, steps: [
            PlannedStep(name: "appear", action: .keep),
            PlannedStep(name: "remove", action: .unmount),
            PlannedStep(name: "removed-settled", action: .keep),
            PlannedStep(name: "reinsert", action: .remount),
            PlannedStep(name: "value-after-reinsert", action: .setInt(1)),
        ]),
    ]
}

enum ProbeTiming {
    /// Frames allowed for the appearance pass and any initial delivery.
    static let appearanceFrames = 3
    /// Frames per step: one to commit, two to deliver and settle.
    static let framesPerStep = 3
}

// MARK: - Scenario state

/// Published state of one mounted scenario row, fed by the runner.
@MainActor
final class ScenarioProbe: ObservableObject, Identifiable {
    let kind: ScenarioKind
    let tally = ComparisonTally()
    let weakReference = WeakReference()

    /// Value handed to the seam.
    @Published private(set) var value: ObservedValue
    /// Modifier override identity; changing it remounts the observed subtree.
    @Published private(set) var identity = 0
    /// Not read by `body`: bumping it re-renders the row while the observed
    /// value and the identity stay unchanged.
    @Published private(set) var recomputeTicks = 0

    /// `body` evaluations so far; which render pass delivered a callback.
    private(set) var renders = 0
    private var observations: [DeliveredObservation] = []
    private var drainedComparisons = 0

    init(kind: ScenarioKind) {
        self.kind = kind
        switch kind {
        case .optionalValue:
            value = .optionalInt(nil)
        case .customEquatable:
            value = .custom(CustomValue(tracked: 0, ignored: 0, tally: tally))
        default:
            value = .int(0)
        }
    }

    /// Stable identity for the row list; the scenario name is unique in the matrix.
    nonisolated var id: String { kind.rawValue }

    /// `initial:` the seam is created with.
    var initial: Bool { kind.initial }

    /// Whether the trace should report object lifetime for this scenario.
    var tracksObject: Bool { kind == .removal }

    /// Whether the observed content, and the object it owns, are in the
    /// hierarchy. Only the `removal` scenario toggles this.
    @Published private(set) var contentMounted = true

    func noteRender() {
        renders += 1
    }

    func adopt(_ object: ProbeObject) {
        weakReference.value = object
    }

    func deliver(old: ObservedValue, new: ObservedValue) {
        observations.append(
            DeliveredObservation(
                old: ObservedValueKey(old).traceText,
                new: ObservedValueKey(new).traceText,
                render: renders
            )
        )
    }

    func drainObservations() -> [DeliveredObservation] {
        defer { observations.removeAll() }
        return observations
    }

    /// Comparisons `CustomValue` made since the previous drain, rebased by
    /// `drain` so a final step report does not double-count an earlier one.
    func equalityComparisonsSinceDrain() -> Int {
        let delta = tally.count - drainedComparisons
        drainedComparisons = tally.count
        return delta
    }

    func apply(_ action: ProbeAction) {
        switch action {
        case .keep:
            return
        case .setInt(let next):
            value = .int(next)
        case .setOptionalInt(let next):
            value = .optionalInt(next)
        case .setCustom(let tracked, let ignored):
            value = .custom(CustomValue(tracked: tracked, ignored: ignored, tally: tally))
        case .coalescedInts:
            value = .int(1)
            value = .int(2)
            value = .int(3)
        case .recompute:
            recomputeTicks += 1
        case .newIdentity:
            identity += 1
        case .unmount:
            contentMounted = false
        case .remount:
            contentMounted = true
        }
    }
}

// MARK: - Frame gate

/// Resumes on real display refreshes, so consecutive steps land in different
/// frames instead of one coalesced commit. The probe app must be foreground.
@MainActor
final class FrameGate: NSObject {
    private var pending: CheckedContinuation<Void, Never>?
    private var link: CADisplayLink?

    func waitForFrames(_ count: Int) async {
        for _ in 0 ..< count {
            await waitForFrame()
        }
    }

    private func waitForFrame() async {
        precondition(pending == nil, "FrameGate waits one frame at a time")
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            pending = continuation
            let link = CADisplayLink(target: self, selector: #selector(advance))
            link.add(to: .main, forMode: .common)
            self.link = link
        }
    }

    @objc private func advance() {
        link?.invalidate()
        link = nil
        let continuation = pending
        pending = nil
        continuation?.resume()
    }
}

// MARK: - Runner

/// Applies `ProbeMatrix` one step per frame group and writes the trace after
/// every step, so a partial file still identifies where a run stopped.
@MainActor
final class ProbeRunner: ObservableObject {
    let probes: [ScenarioProbe]

    private let gate = FrameGate()
    private let logger = Logger(subsystem: "OmniKit.onchange-probe", category: "reference")
    private var recorded: [ScenarioKind: [StepRecord]] = [:]
    private var isComplete = false

    init() {
        probes = ProbeMatrix.plans.map { ScenarioProbe(kind: $0.kind) }
    }

    func run() async {
        await gate.waitForFrames(ProbeTiming.appearanceFrames)
        writeTrace()

        for plan in ProbeMatrix.plans {
            guard let probe = probes.first(where: { $0.kind == plan.kind }) else { continue }
            for step in plan.steps {
                probe.apply(step.action)
                await gate.waitForFrames(ProbeTiming.framesPerStep)
                record(step: step, of: probe)
                writeTrace()
            }
        }

        isComplete = true
        writeTrace()
    }

    private func record(step: PlannedStep, of probe: ScenarioProbe) {
        let stepRecord = StepRecord(
            step: step.name,
            frames: ProbeTiming.framesPerStep,
            observations: probe.drainObservations(),
            renderGenerations: probe.renders,
            equalityComparisons: probe.equalityComparisonsSinceDrain(),
            weakObjectAlive: probe.tracksObject ? probe.weakReference.value != nil : nil
        )
        recorded[probe.kind, default: []].append(stepRecord)
    }

    private func writeTrace() {
        let document = TraceDocument(
            schemaVersion: TraceSchema.version,
            matrixVersion: TraceSchema.matrixVersion,
            reference: probeImplementation,
            host: TraceHost(
                osVersion: ProcessInfo.processInfo.operatingSystemVersionString,
                sdk: Bundle.main.infoDictionary?["DTSDKName"] as? String
            ),
            scenarios: ProbeMatrix.plans.map { plan in
                ScenarioRecord(
                    scenario: plan.kind.rawValue,
                    initial: plan.kind.initial,
                    observedKind: plan.kind.observedKind,
                    weakObjectTracked: plan.kind == .removal,
                    steps: recorded[plan.kind] ?? []
                )
            },
            completed: isComplete
        )
        do {
            try TraceFile.write(document)
        } catch {
            logger.error("trace write failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

enum TraceFile {
    /// Writes through `.atomic`, so a reader never sees a partial document.
    static func write(_ document: TraceDocument) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let url = try FileManager.default
            .url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent(TraceSchema.fileName)
        try encoder.encode(document).write(to: url, options: .atomic)
    }
}

// MARK: - Modifier seam

/// The only place that chooses how a value change is observed.
///
/// An iOS 16 reference build replaces this one function and leaves the whole
/// matrix untouched. There is deliberately no `#available` fallback: silently
/// substituting `onChange(of:perform:)` would report `initial: true` semantics
/// the platform never delivered, and lose the old value entirely.
extension View {
    func observedChange<Value: Equatable>(
        of value: Value,
        initial: Bool,
        deliver: @escaping (Value, Value) -> Void
    ) -> some View {
        #if OD_PROVIDER
        probeChange(of: value, initial: initial, deliver)
        #elseif OD_FALLBACK
        modifier(TwoValueOnChange(value: value, initial: initial, action: deliver))
        #else
        onChange(of: value, initial: initial) { old, new in
            deliver(old, new)
        }
        #endif
    }
}

#if OD_PROVIDER
private let probeImplementation = "ProbeProvider.probeChange"
#elseif OD_FALLBACK
private let probeImplementation = "OmniKit.TwoValueOnChange"
#else
private let probeImplementation = "onChange(of:initial:)"
#endif

/// One row: a real mounted view whose observed content carries the seam.
struct ScenarioRow: View {
    @ObservedObject var probe: ScenarioProbe

    var body: some View {
        let _ = probe.noteRender()
        VStack(alignment: .leading, spacing: 4) {
            Text("\(probe.kind.rawValue) [\(ObservedValueKey(probe.value).traceText)] initial: \(probe.initial ? "true" : "false")")
                .font(.caption)
            if probe.contentMounted {
                observed
            } else {
                Text("removed")
                    .font(.caption)
            }
        }
    }

    private var observed: some View {
        let captured = probe.value
        return content(captured)
            .observedChange(of: captured, initial: probe.initial) { old, new in
                probe.deliver(old: old, new: new)
            }
            .id(probe.identity)
    }

    /// The removal scenario observes an owned object; every other scenario
    /// observes a rendered value.
    @ViewBuilder
    private func content(_ value: ObservedValue) -> some View {
        if probe.kind == .removal {
            ProbeObjectHolder(probe: probe)
        } else {
            Text(ObservedValueKey(value).traceText)
                .font(.body.monospaced())
        }
    }
}

/// Holds the observed object only while mounted. Removing the row content
/// destroys this state, so the probe's weak handle reports the release.
private struct ProbeObjectHolder: View {
    let probe: ScenarioProbe
    @State private var object = ProbeObject()

    var body: some View {
        Text("object")
            .onAppear { probe.adopt(object) }
    }
}

struct ReferenceRootView: View {
    @StateObject private var runner = ProbeRunner()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(probeImplementation)
                    .font(.headline)
                ForEach(runner.probes) { probe in
                    ScenarioRow(probe: probe)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .task { await runner.run() }
    }
}

@main
struct OnChangeReferenceApp: App {
    var body: some Scene {
        WindowGroup {
            ReferenceRootView()
        }
    }
}
