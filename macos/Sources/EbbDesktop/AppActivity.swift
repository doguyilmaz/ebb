import AppKit
import Combine
import EbbRuntime

@MainActor
final class AppActivity: ObservableObject {
    @Published private(set) var runningPaths: Set<String> = []
    @Published private(set) var runningApplications: [BrewRunningApplication] = []
    private var observers: Set<AnyCancellable> = []

    init(runningPaths: Set<String>, bundleIDs: Set<String> = []) {
        self.runningPaths = runningPaths
        runningApplications = runningPaths.map { BrewRunningApplication(path: $0, bundleID: nil, name: URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent) } + bundleIDs.map { BrewRunningApplication(path: nil, bundleID: $0, name: $0) }
    }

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
    func requestQuit(applications: [BrewApplication]) {
        for app in NSWorkspace.shared.runningApplications {
            let current = BrewRunningApplication(path: app.bundleURL?.path, executablePath: app.executableURL?.path, bundleID: app.bundleIdentifier, name: app.localizedName ?? "Application")
            if applications.contains(where: { $0.matches(current) }) { app.terminate() }
        }
    }

    private func reload() {
        runningPaths = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.path })
        runningApplications = BrewRunningApplications.snapshot()
    }
}
