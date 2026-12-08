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
        let values = Observations { model.value }
        var iterator = values.makeAsyncIterator()
        let first = await iterator.next(isolation: MainActor.shared)
        precondition(first == 1)
        Task { @MainActor in model.value = 42 }
        let second = await iterator.next(isolation: MainActor.shared)
        precondition(second == 42)
        print("PASS: first and changed observation")
    }
}
