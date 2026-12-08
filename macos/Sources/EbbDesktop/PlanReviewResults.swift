import EbbCore
import Foundation

struct PlanReviewResults: Sendable {
    enum Scope: Hashable {
        case all, attention, outcome(PlanReviewOutcome)

        var outcome: PlanReviewOutcome? {
            if case .outcome(let outcome) = self { return outcome }
            return nil
        }
    }

    enum Row: Sendable {
        case receipt(EbbCore.Operation)
        case planned(index: Int, item: PlanItem, unprocessed: Bool)

        var needsAttention: Bool {
            switch self {
            case .receipt(let operation): OperationReceipt(operation: operation, restored: false).needsAttention
            case .planned(_, _, let unprocessed): unprocessed
            }
        }

        var outcome: PlanReviewOutcome? {
            switch self {
            case .receipt(let operation): PlanReviewOutcome(operation: operation)
            case .planned(_, _, let unprocessed): unprocessed ? .unprocessed : .kept
            }
        }

        func matches(_ query: String) -> Bool {
            switch self {
            case .receipt(let operation):
                return operation.path.localizedStandardContains(query) ||
                    operation.retainedPath?.localizedStandardContains(query) == true ||
                    OperationReceipt(operation: operation, restored: false).name.localizedStandardContains(query)
            case .planned(_, let item, _):
                return PlanReviewFilter.matches(item, query: query)
            }
        }
    }

    private let operations: [EbbCore.Operation]
    private let items: [PlanItem]
    private let manualIndices: [Int]
    private let processed: Int
    let attentionIndices: [Int]
    let outcomeIndices: [PlanReviewOutcome: [Int]]
    let tallies: [PlanReviewTally]

    init(result: PlanResult, items: [PlanItem]) {
        let processed = items.count - min(items.count, max(0, result.unprocessed))
        self.processed = processed
        self.items = items
        operations = result.ops
        let manual = (0..<processed).filter { items[$0].action.kind == "manual" }
        manualIndices = manual
        let tailStart = result.ops.count + manual.count
        let unprocessed = tailStart..<(tailStart + items.count - processed)
        var attention: [Int] = []
        var outcomes: [PlanReviewOutcome: [Int]] = [:]
        let reviewed = (0..<processed).lazy.map { items[$0] }.filter { $0.action.kind != "manual" }
        var reviewedItem = reviewed.makeIterator()
        for (index, operation) in result.ops.enumerated() {
            let row = Row.receipt(operation)
            // An item the review already listed as kept stayed as the person confirmed.
            let item = reviewedItem.next()
            let keptAsReviewed = operation.result == "refused" && item?.path == operation.path && item?.blocked?.isEmpty == false
            if row.needsAttention && !keptAsReviewed { attention.append(index) }
            if let outcome = row.outcome { outcomes[outcome, default: []].append(index) }
        }
        if !manual.isEmpty { outcomes[.kept, default: []].append(contentsOf: result.ops.count..<tailStart) }
        if !unprocessed.isEmpty {
            outcomes[.unprocessed] = Array(unprocessed)
            attention.append(contentsOf: unprocessed)
        }
        attentionIndices = attention
        outcomeIndices = outcomes
        tallies = PlanReviewTally.completed(result)
    }

    var indices: Range<Int> { 0..<(operations.count + manualIndices.count + (items.count - processed)) }
    var initialScope: Scope {
        !attentionIndices.isEmpty && attentionIndices.count < indices.count ? .attention : .all
    }

    func scopedIndices(_ scope: Scope) -> [Int]? {
        switch scope {
        case .all: nil
        case .attention: attentionIndices
        case .outcome(let outcome): outcomeIndices[outcome] ?? []
        }
    }

    subscript(index: Int) -> Row {
        if index < operations.count { return .receipt(operations[index]) }
        let offset = index - operations.count
        if offset < manualIndices.count {
            let index = manualIndices[offset]
            return .planned(index: index, item: items[index], unprocessed: false)
        }
        let index = processed + (offset - manualIndices.count)
        return .planned(index: index, item: items[index], unprocessed: true)
    }
}
