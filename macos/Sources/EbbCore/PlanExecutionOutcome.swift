import Foundation

public enum PlanExecutionOutcome: Sendable, Equatable {
    case completed(PlanResult)
    case needsAttention(result: PlanResult, status: Int, message: String)

    public var result: PlanResult {
        switch self {
        case .completed(let result), .needsAttention(let result, _, _): result
        }
    }

    public var attentionMessage: String? {
        if case .needsAttention(_, _, let message) = self { return message }
        return nil
    }

    public var requiresAttention: Bool {
        attentionMessage != nil || result.failed > 0 || result.unprocessed > 0
    }
}
