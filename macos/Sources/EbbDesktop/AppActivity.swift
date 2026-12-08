import AppKit
import Combine
import EbbRuntime

@MainActor
final class AppActivity: ObservableObject {
    @Published private(set) var runningPaths: Set<String> = []
    @Published private(set) var runningApplications: [BrewRunningApplication] = []
    @Published private(set) var isChecking = false
    private let collect: @Sendable () async -> [BrewRunningApplication]
    private var observers: Set<AnyCancellable> = []
    private var reloadTask: Task<Void, Never>?
    private var reloadRequested = false

    init(runningPaths: Set<String>, bundleIDs: Set<String> = []) {
        collect = { [] }
        self.runningPaths = runningPaths
        runningApplications = runningPaths.map { BrewRunningApplication(path: $0, bundleID: nil, name: URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent) } + bundleIDs.map { BrewRunningApplication(path: nil, bundleID: $0, name: $0) }
    }

    init(collect: @escaping @Sendable () async -> [BrewRunningApplication] = {
        await Task.detached(priority: .userInitiated) { BrewRunningApplications.collect() }.value
    }, center: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        self.collect = collect
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            center.publisher(for: name)
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.scheduleReload() }
                .store(in: &observers)
        }
        scheduleReload()
    }

    deinit {
        reloadTask?.cancel()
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

    func scheduleReload() {
        if reloadTask != nil {
            reloadRequested = true
            return
        }
        isChecking = true
        reloadTask = Task { [weak self, collect] in
            while !Task.isCancelled {
                let snapshot = await collect()
                guard !Task.isCancelled, let self else { return }
                if self.reloadRequested {
                    self.reloadRequested = false
                    continue
                }
                let paths = Set(snapshot.compactMap(\.path))
                if self.runningPaths != paths { self.runningPaths = paths }
                if self.runningApplications != snapshot { self.runningApplications = snapshot }
                self.reloadTask = nil
                self.isChecking = false
                return
            }
        }
    }
}
