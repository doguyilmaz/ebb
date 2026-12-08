import EbbCore
import EbbRuntime

actor ArchitecturePendingRead {
    private var pending: [String: CheckedContinuation<ApplicationArchitectureReport, Error>] = [:]
    private var observers: [String: CheckedContinuation<Void, Never>] = [:]
    func read(_ app: ApplicationMetadata) async throws -> ApplicationArchitectureReport {
        try await withCheckedThrowingContinuation { continuation in
            pending[app.bundleId] = continuation
            observers.removeValue(forKey: app.bundleId)?.resume()
        }
    }
    func waitForRead(_ id: String) async {
        if pending[id] != nil { return }
        await withCheckedContinuation { observers[id] = $0 }
    }
    func finish(_ id: String, report: ApplicationArchitectureReport) {
        pending.removeValue(forKey: id)?.resume(returning: report)
    }
}
