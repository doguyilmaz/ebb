import EbbCore

enum PlanReviewAction: String, CaseIterable, Sendable {
    // Presentation order only. Execution uses the original plan and indices.
    case permanent, tool, other, trash, kept

    init(item: PlanItem) {
        if item.blocked != nil || item.action.kind == "manual" {
            self = .kept
            return
        }
        switch item.action.kind {
        case "trash": self = .trash
        case "delete", "empty-trash": self = .permanent
        case "command": self = .tool
        default: self = .other
        }
    }

    var title: String {
        switch self {
        case .trash: "To Trash"
        case .permanent: "Permanent deletion"
        case .tool: "Cleanup tools"
        case .other: "Other actions"
        case .kept: "Kept"
        }
    }

    var tone: PlanReviewTally.Tone {
        switch self {
        case .trash: .action
        case .kept: .kept
        default: .caution
        }
    }
}

struct PlanReviewGroupSizes: Sendable {
    private var values: [PlanReviewAction: UInt64] = [:]

    private var unknown: Set<PlanReviewAction> = []
    var hasUnknownSize: Bool { !unknown.isEmpty }

    subscript(action: PlanReviewAction) -> UInt64? { unknown.contains(action) ? nil : values[action] }

    mutating func add(_ bytes: UInt64?, for action: PlanReviewAction) {
        guard action == .trash || action == .permanent else { return }
        guard let bytes else { unknown.insert(action); return }
        let (total, overflow) = values[action, default: 0].addingReportingOverflow(bytes)
        values[action] = overflow ? .max : total
    }
}
