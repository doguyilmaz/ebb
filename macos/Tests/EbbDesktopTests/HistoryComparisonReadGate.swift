import EbbCore

actor HistoryComparisonReadGate {
    private var response: CheckedContinuation<DiffResponse, any Error>?
    private var observer: CheckedContinuation<Void, Never>?
    private var started = false
    func read() async throws -> DiffResponse {
        started = true; observer?.resume(); observer = nil
        return try await withCheckedThrowingContinuation { response = $0 }
    }
    func waitUntilHeld() async {
        if started { return }
        await withCheckedContinuation { observer = $0 }
    }
    func release(_ result: Result<DiffResponse, any Error>) { response?.resume(with: result); response = nil }
}
