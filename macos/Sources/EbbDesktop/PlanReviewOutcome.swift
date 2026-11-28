import EbbCore

enum PlanReviewOutcome: String, Sendable {
    case trashed, completed, kept, partial, failed, unprocessed

    init?(operation: EbbCore.Operation) {
        switch operation.result {
        case "done":
            self = operation.action == "trash" ? .trashed : .completed
        case "refused":
            self = .kept
        case "failed":
            self = operation.trashOutcome?.didRemoveItems == true ? .partial : .failed
        default:
            return nil
        }
    }

    var title: String {
        switch self {
        case .trashed: "In Trash"
        case .completed: "Completed"
        case .kept: "Kept"
        case .partial: "Partial"
        case .failed: "Failed"
        case .unprocessed: "Unprocessed"
        }
    }

    var tone: PlanReviewTally.Tone {
        switch self {
        case .trashed, .completed: .action
        case .kept: .kept
        case .partial, .failed, .unprocessed: .caution
        }
    }
}
