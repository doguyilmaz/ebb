import AppKit
import Combine

@MainActor
final class AppActivity: ObservableObject {
    @Published private(set) var runningPaths: Set<String> = []
    private var observers: Set<AnyCancellable> = []

    init(runningPaths: Set<String>) { self.runningPaths = runningPaths }

    init() {
        reload()
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.publisher(for: name)
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.reload() }
                .store(in: &observers)
        }
    }

    func requestQuit(path: String) {
        for app in NSWorkspace.shared.runningApplications where app.bundleURL?.path == path {
            app.terminate()
        }
    }

    private func reload() {
        runningPaths = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.path })
    }
}
