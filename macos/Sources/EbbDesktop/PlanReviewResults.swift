import EbbCore
import Foundation

struct PlanReviewResults: Sendable {
    enum Row: Sendable {
        case receipt(EbbCore.Operation)
        case planned(index: Int, item: PlanItem, unprocessed: Bool)

        var needsAttention: Bool {
            switch self {
            case .receipt(let operation): OperationReceipt(operation: operation, restored: false).needsAttention
            case .planned(_, _, let unprocessed): unprocessed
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

    init(result: PlanResult, items: [PlanItem]) {
        let processed = items.count - min(items.count, max(0, result.unprocessed))
        self.processed = processed
        self.items = items
        operations = result.ops
        let manual = (0..<processed).filter { items[$0].action.kind == "manual" }
        manualIndices = manual
        let tailStart = result.ops.count + manual.count
        attentionIndices = result.ops.indices.filter { Row.receipt(result.ops[$0]).needsAttention }
            + (tailStart..<(tailStart + items.count - processed))
    }

    var indices: Range<Int> { 0..<(operations.count + manualIndices.count + (items.count - processed)) }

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
