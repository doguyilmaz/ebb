import EbbCore
import Foundation

/// A view of recorded targets. Confirmation continues to use the original plan.
struct PlanReviewFilter: Sendable {
    static let backgroundThreshold = 2_048
    let query: String
    let indices: [Int]
    let groups: [PlanReviewAction: [Int]]
    let groupSizes: PlanReviewGroupSizes
    let helperStops: Int
    let attentionIndices: [Int]
    let outcomeIndices: [PlanReviewOutcome: [Int]]

    enum Source: Sendable {
        case plan([PlanItem])
        case results(PlanReviewResults)

        var count: Int {
            switch self {
            case .plan(let items): items.count
            case .results(let results): results.indices.count
            }
        }
    }

    init?(query: String, items: [PlanItem]) {
        self.init(query: query, source: .plan(items))
    }

    init?(query: String, source: Source) {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nil }
        var indices: [Int] = []
        var groups: [PlanReviewAction: [Int]] = [:]
        var groupSizes = PlanReviewGroupSizes()
        var helperStops = 0
        var attentionIndices: [Int] = []
        var outcomeIndices: [PlanReviewOutcome: [Int]] = [:]
        for index in 0..<source.count {
            if index.isMultiple(of: 128), Task.isCancelled { return nil }
            switch source {
            case .plan(let items):
                let item = items[index]
                guard Self.matches(item, query: query) else { continue }
                indices.append(index)
                let action = PlanReviewAction(item: item)
                groups[action, default: []].append(index)
                if action == .trash && item.action.unload { helperStops += 1 }
                groupSizes.add(PlanItemPresentation(item: item).reviewedBytes, for: action)
            case .results(let results):
                let row = results[index]
                if row.matches(query) {
                    indices.append(index)
                    if row.needsAttention { attentionIndices.append(index) }
                    if let outcome = row.outcome { outcomeIndices[outcome, default: []].append(index) }
                }
            }
        }
        self.query = query
        self.indices = indices
        self.groups = groups
        self.groupSizes = groupSizes
        self.helperStops = helperStops
        self.attentionIndices = attentionIndices
        self.outcomeIndices = outcomeIndices
    }

    func resultIndices(_ scope: PlanReviewResults.Scope) -> [Int] {
        switch scope {
        case .all: indices
        case .attention: attentionIndices
        case .outcome(let outcome): outcomeIndices[outcome] ?? []
        }
    }

    static func searchInBackground(query: String, items: [PlanItem]) async -> Self? {
        await searchInBackground(query: query, source: .plan(items))
    }

    static func searchInBackground(query: String, source: Source) async -> Self? {
        let worker = Task.detached(priority: .userInitiated) { Self(query: query, source: source) }
        return await withTaskCancellationHandler {
            let result = await worker.value
            return Task.isCancelled ? nil : result
        } onCancel: {
            worker.cancel()
        }
    }

    static func matches(_ item: PlanItem, query: String) -> Bool {
        item.path.localizedStandardContains(query) ||
            ((item.title != nil || item.appContext != nil) && PlanItemPresentation(item: item).title.localizedStandardContains(query))
    }
}
