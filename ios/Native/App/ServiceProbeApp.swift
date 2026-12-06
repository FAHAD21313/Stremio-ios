import SwiftUI
import UIKit

private actor ServiceRuntime {
    static let shared = ServiceRuntime()

    // One owner for store access and for callback delivery from the C workers.
    // This isolated target starts neither the legacy app lifecycle nor any renderer.
    func check() async -> Bool {
        do {
            let bundle = Bundle.main
            guard let fixture = bundle.url(forResource: "ServiceProbe", withExtension: "json"),
                  let certificate = bundle.url(forResource: "cacert", withExtension: "pem") else {
                return false
            }
            let directory = try FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask,
                appropriateFor: nil, create: true
            ).appendingPathComponent("ServicesProbe", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

            var result = sb_probe_start(directory.path, certificate.path, fixture.path)
            let start = ProcessInfo.processInfo.systemUptime
            while result == SBProbePending {
                try Task.checkCancellation()
                guard ProcessInfo.processInfo.systemUptime - start < 10 else { return false }
                result = sb_probe_pump()
                if result == SBProbePending {
                    try await Task.sleep(nanoseconds: 50_000_000)
                }
            }
            return result == SBProbePassed
        } catch {
            return false
        }
    }
}

@MainActor
private final class ProbeModel: ObservableObject {
    @Published private(set) var status = "Checking C services…"
    private let runtime = ServiceRuntime.shared
    private var task: Task<Void, Never>?
    private var finished = false

    func resume() {
        guard task == nil, !finished else { return }
        task = Task { [weak self, runtime] in
            let passed = await runtime.check()
            guard !Task.isCancelled, let self = self else { return }
            self.status = passed ? "C services passed" : "C services failed"
            self.finished = true
            self.task = nil
        }
    }

    func pause() {
        task?.cancel()
        task = nil
    }
}

private struct ProbeView: View {
    @ObservedObject var model: ProbeModel

    var body: some View {
        Text(model.status)
            .font(.title2)
            .multilineTextAlignment(.center)
            .padding()
    }
}

@main
final class ServiceProbeAppDelegate: UIResponder, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting session: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = ServiceProbeSceneDelegate.self
        return configuration
    }
}

final class ServiceProbeSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private let model = ProbeModel()

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: ProbeView(model: model))
        self.window = window
        window.makeKeyAndVisible()
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        model.resume()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        model.pause()
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        model.pause()
    }
}
