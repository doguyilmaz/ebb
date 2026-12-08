import AppKit
import Combine
import Foundation

@MainActor
final class BrewLaunchMonitor {
    let events: AsyncStream<String>
    private var continuation: AsyncStream<String>.Continuation?
    private var observers: Set<AnyCancellable> = []
    private let applications: [BrewApplication]
    init(applications: [BrewApplication], center: NotificationCenter = NSWorkspace.shared.notificationCenter, running: @MainActor () -> [BrewRunningApplication] = BrewRunningApplications.snapshot) throws {
        self.applications = applications
        let channel = AsyncStream<String>.makeStream(bufferingPolicy: .bufferingNewest(1))
        events = channel.stream; continuation = channel.continuation
        for name in [NSWorkspace.willLaunchApplicationNotification, NSWorkspace.didLaunchApplicationNotification] {
            center.publisher(for: name).receive(on: RunLoop.main).sink { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                self?.receive(BrewRunningApplication(path: app.bundleURL?.path, executablePath: app.executableURL?.path, bundleID: app.bundleIdentifier, name: app.localizedName ?? "Application"))
            }.store(in: &observers)
        }
        if let open = running().first(where: { app in applications.contains { $0.matches(app) } }) {
            stop(); throw BrewError.applicationRunning(open.name)
        }
    }
    func receive(_ running: BrewRunningApplication) {
        guard applications.contains(where: { $0.matches(running) }) else { return }
        continuation?.yield(running.name)
    }
    func stop() { observers.removeAll(); continuation?.finish(); continuation = nil }
}
