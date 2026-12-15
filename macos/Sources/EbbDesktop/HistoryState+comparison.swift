import EbbCore
import Foundation

extension HistoryState {
    func comparison(for key: HistoryComparisonKey) -> DiffResponse? {
        guard comparisonKey == key, let diff, key.matches(diff) else { return nil }
        return diff
    }

    func loadComparison(for key: HistoryComparisonKey? = nil, read: @Sendable () async throws -> DiffResponse) async {
        if let key, comparison(for: key) != nil { return }
        let request = UUID(); comparisonRequest = request
        comparisonKey = key
        loading = true; error = nil; diff = nil
        defer { if comparisonRequest == request { loading = false } }
        do {
            let value = try await read()
            if let key, !key.matches(value) { throw EbbClientError.invalidResponse }
            if comparisonRequest == request, !Task.isCancelled { diff = value }
        } catch { if comparisonRequest == request, !Task.isCancelled { self.error = error.localizedDescription } }
    }

    /// Keep one completed comparison for a return visit. Never retain an in-flight read or a large result.
    func leaveComparison() {
        if loading || error != nil || (diff?.changes.count ?? 0) > 1_000 { clearComparison() }
    }

    func clearComparison() {
        guard comparisonKey != nil || loading || error != nil || diff != nil else { return }
        comparisonRequest = UUID(); comparisonKey = nil; loading = false; error = nil; diff = nil
    }
}
