import UIKit
import Observation

@available(iOS 17.0, *)
final class Probe: Observable {
    let registrar = ObservationRegistrar()
    private var storage = 0
    var value: Int {
        get { registrar.access(self, keyPath: \.value); return storage }
        set { registrar.withMutation(of: self, keyPath: \.value) { storage = newValue } }
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func increment() { lock.lock(); defer { lock.unlock() }; count += 1 }
    var value: Int { lock.lock(); defer { lock.unlock() }; return count }
}

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let probe = Probe()
        let changes = Counter()
        withObservationTracking { _ = probe.value } onChange: { changes.increment() }
        probe.value = 42
        let label = UILabel()
        label.text = changes.value == 1 && probe.value == 42 ? "OmniKit Observation PASS" : "OmniKit Observation FAIL"
        label.textAlignment = .center
        let controller = UIViewController()
        controller.view.backgroundColor = .systemBackground
        controller.view.addSubview(label)
        label.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([label.centerXAnchor.constraint(equalTo: controller.view.centerXAnchor), label.centerYAnchor.constraint(equalTo: controller.view.centerYAnchor)])
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}
