import EbbCore
import Foundation

extension HistoryState {
    func loadComparison(read: @Sendable () async throws -> DiffResponse) async {
        let request = UUID(); comparisonRequest = request
        loading = true; error = nil; diff = nil
        defer { if comparisonRequest == request { loading = false } }
        do {
            let value = try await read()
            if comparisonRequest == request, !Task.isCancelled { diff = value }
        } catch { if comparisonRequest == request, !Task.isCancelled { self.error = error.localizedDescription } }
    }
    func clearComparison() {
        comparisonRequest = UUID(); loading = false; error = nil; diff = nil
    }
}
