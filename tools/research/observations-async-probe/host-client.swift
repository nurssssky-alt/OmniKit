import Observation
@MainActor final class Model: Observable {
    let registrar = ObservationRegistrar()
    private var storage = 1
    var value: Int {
        get { registrar.access(self, keyPath: \.value); return storage }
        set { registrar.withMutation(of: self, keyPath: \.value) { storage = newValue } }
    }
}
@globalActor actor WorkerActor { static let shared = WorkerActor() }
@WorkerActor final class Worker: Observable {
    let registrar = ObservationRegistrar()
    private var storage = 1
    var value: Int {
        get { registrar.access(self, keyPath: \.value); return storage }
        set { registrar.withMutation(of: self, keyPath: \.value) { storage = newValue } }
    }
    func observations() -> Observations<Int, Never> { Observations { self.value } }
    func update(_ value: Int) { self.value = value }
    func updateTwice() { value = 100; value = 101 }
}
@MainActor func consumeGeneric<S: AsyncSequence>(_ sequence: S, model: Model) async throws where S.Element == Int {
    var received = 0
    for try await value in sequence {
        MainActor.preconditionIsolated()
        received += 1
        if received == 1 {
            precondition(value == 1)
            Task { @MainActor in model.value = 9 }
        } else {
            precondition(value == 9)
            break
        }
    }
    precondition(received == 2)
}
enum ProbeError: Error { case expected }
@main struct Main {
    @MainActor static func main() async {
        let model = Model()
        let sequence = Observations { model.value }
        var first = sequence.makeAsyncIterator()
        var second = sequence.makeAsyncIterator()
        let a = await first.next(isolation: MainActor.shared)
        let b = await second.next(isolation: MainActor.shared)
        precondition(a == 1 && b == 1)
        Task { @MainActor in model.value = 42 }
        let changedA = await first.next(isolation: MainActor.shared)
        let changedB = await second.next(isolation: MainActor.shared)
        precondition(changedA == 42 && changedB == 42)
        let waiting = Task { @MainActor in
            var iterator = sequence.makeAsyncIterator()
            let initial = await iterator.next(isolation: MainActor.shared)
            precondition(initial == 42)
            return await iterator.next(isolation: MainActor.shared)
        }
        await Task.yield()
        waiting.cancel()
        let cancelled = await waiting.value
        precondition(cancelled == nil)
        let errorModel = Model()
        let errors = Observations { () throws(ProbeError) -> Int in
            let value = errorModel.value
            if value < 0 { throw .expected }
            return value
        }
        var errorIterator = errors.makeAsyncIterator()
        let beforeError = try! await errorIterator.next(isolation: MainActor.shared)
        precondition(beforeError == 1)
        Task { @MainActor in errorModel.value = -1 }
        do {
            _ = try await errorIterator.next(isolation: MainActor.shared)
            preconditionFailure("expected an observation error")
        } catch {
            precondition(error == .expected)
        }
        let afterError = try! await errorIterator.next(isolation: MainActor.shared)
        precondition(afterError == nil)

        let finishModel = Model()
        let finite = Observations<Int, Never>.untilFinished {
            let value = finishModel.value
            return value > 1 ? .finish : .next(value)
        }
        var finiteIterator = finite.makeAsyncIterator()
        let beforeFinish = await finiteIterator.next(isolation: MainActor.shared)
        precondition(beforeFinish == 1)
        Task { @MainActor in finishModel.value = 2 }
        let finished = await finiteIterator.next(isolation: MainActor.shared)
        let stillFinished = await finiteIterator.next(isolation: MainActor.shared)
        precondition(finished == nil && stillFinished == nil)
        let worker = await Worker()
        let workerSequence = await worker.observations()
        var workerIterator = workerSequence.makeAsyncIterator()
        let workerInitial = await workerIterator.next(isolation: MainActor.shared)
        precondition(workerInitial == 1)
        Task { await worker.update(77) }
        let workerChanged = await workerIterator.next(isolation: MainActor.shared)
        precondition(workerChanged == 77)
        Task { await worker.updateTwice() }
        let coalesced = await workerIterator.next(isolation: MainActor.shared)
        precondition(coalesced == 101)
        let genericModel = Model()
        try! await consumeGeneric(Observations { genericModel.value }, model: genericModel)
        let directModel = Model()
        var directIterator = Observations { directModel.value }.makeAsyncIterator()
        let directInitial = try! await directIterator.next()
        precondition(directInitial == 1)
        Task { @MainActor in directModel.value = 11 }
        let directChanged = try! await directIterator.next()
        MainActor.preconditionIsolated()
        precondition(directChanged == 11)
        print("PASS: iterators, cancellation, errors, finish, actors and generic iteration")
    }
}
