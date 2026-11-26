import EbbCore
import Foundation

/// A view of recorded targets. Confirmation continues to use the original plan.
struct PlanReviewFilter: Sendable {
    static let backgroundThreshold = 2_048
    let query: String
    let indices: [Int]
    let groups: [PlanReviewAction: [Int]]

    init?(query: String, items: [PlanItem]) {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nil }
        var indices: [Int] = []
        var groups: [PlanReviewAction: [Int]] = [:]
        for (index, item) in items.enumerated() {
            if index.isMultiple(of: 128), Task.isCancelled { return nil }
            let matches = item.path.localizedStandardContains(query) ||
                ((item.title != nil || item.appContext != nil) && PlanItemPresentation(item: item).title.localizedStandardContains(query))
            guard matches else { continue }
            indices.append(index)
            groups[PlanReviewAction(item: item), default: []].append(index)
        }
        self.query = query
        self.indices = indices
        self.groups = groups
    }

    static func searchInBackground(query: String, items: [PlanItem]) async -> Self? {
        let worker = Task.detached(priority: .userInitiated) { Self(query: query, items: items) }
        return await withTaskCancellationHandler {
            let result = await worker.value
            return Task.isCancelled ? nil : result
        } onCancel: {
            worker.cancel()
        }
    }
}
