import Observation
@MainActor final class Model: Observable {
    let registrar = ObservationRegistrar()
    private var storage = 1
    var value: Int {
        get { registrar.access(self, keyPath: \.value); return storage }
        set { registrar.withMutation(of: self, keyPath: \.value) { storage = newValue } }
    }
}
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
        print("PASS: independent iterators and cancellation")
    }
}
