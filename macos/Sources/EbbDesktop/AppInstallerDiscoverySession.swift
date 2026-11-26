import EbbCore
import EbbRuntime
import Foundation
import SwiftUI

@MainActor
final class AppInstallerDiscoverySession: ObservableObject {
    typealias Progress = @Sendable (Int, Int) async -> Void
    typealias Search = @Sendable (@escaping Progress) async throws -> ApplicationInstallerDiscoveryResult

    enum Activity: Equatable {
        case idle
        case checking(processed: Int, total: Int)
        case failed

        var isChecking: Bool {
            if case .checking = self { return true }
            return false
        }
    }

    @Published private(set) var report: ApplicationInstallerDiscoveryResult?
    @Published private(set) var activity = Activity.idle
    private var currentRead: UUID?

    func read(force: Bool, search: Search) async {
        guard !Task.isCancelled, force || report == nil else { return }
        let id = UUID()
        currentRead = id
        activity = .checking(processed: 0, total: 0)
        defer { if currentRead == id { currentRead = nil } }

        do {
            let result = try await search { [weak self] processed, total in
                await self?.acceptProgress(id, processed: processed, total: total)
            }
            try Task.checkCancellation()
            guard currentRead == id else { return }
            report = result
            activity = .idle
        } catch {
            guard currentRead == id else { return }
            activity = Task.isCancelled || error is CancellationError ? .idle : .failed
        }
    }

    func reset() {
        currentRead = nil
        report = nil
        activity = .idle
    }

    private func acceptProgress(_ id: UUID, processed: Int, total: Int) {
        guard currentRead == id, !Task.isCancelled else { return }
        activity = .checking(processed: processed, total: total)
    }
}

extension ApplicationInstallerDiscoveryResult {
    func copies(of app: ApplicationMetadata) -> [ApplicationMetadata] {
        let identifier = app.bundleId.lowercased()
        return apps.filter { $0.bundleId.lowercased() == identifier }
    }
}
