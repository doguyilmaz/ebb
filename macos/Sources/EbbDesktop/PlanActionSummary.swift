import EbbCore

struct PlanReviewTally: Equatable {
    enum Tone {
        case action, kept, caution
    }

    let title: String
    let count: Int
    var tone: Tone = .action
    var action: PlanReviewAction? = nil

    static func completed(_ result: PlanResult) -> [Self] {
        let trashed = result.ops.lazy.filter { $0.result == "done" && $0.action == "trash" }.count
        return [
            Self(title: "In Trash", count: trashed),
            Self(title: "Completed", count: max(0, result.done - trashed)),
            Self(title: "Kept", count: result.refused + result.manual, tone: .kept),
            Self(title: "Failed", count: result.failed, tone: .caution),
            Self(title: "Unprocessed", count: result.unprocessed, tone: .caution)
        ].filter { $0.count > 0 }
    }
}

struct PlanActionSummary {
    let runnableCount: Int
    let tallies: [PlanReviewTally]
    let itemIndices: [PlanReviewAction: [Int]]
    let uniformSafety: String?
    private let kinds: Set<String>

    var movesToTrash: Bool { kinds == ["trash"] }
    var needsCaution: Bool { runnableCount > 0 && !movesToTrash }

    init(plan: Plan) {
        var kinds: Set<String> = []
        var itemIndices: [PlanReviewAction: [Int]] = [:]
        for (index, item) in plan.items.enumerated() {
            let action = PlanReviewAction(item: item)
            itemIndices[action, default: []].append(index)
            if action != .kept { kinds.insert(item.action.kind) }
        }
        self.itemIndices = itemIndices
        self.kinds = kinds
        runnableCount = plan.items.count - (itemIndices[.kept]?.count ?? 0)
        if let safety = plan.items.first?.safety, plan.items.allSatisfy({ $0.safety == safety }) {
            uniformSafety = safety
        } else {
            uniformSafety = nil
        }
        tallies = PlanReviewAction.allCases.compactMap { action in
            guard let indices = itemIndices[action] else { return nil }
            return PlanReviewTally(title: action.title, count: indices.count, tone: action.tone, action: action)
        }
    }

    var actionTitle: String {
        let items = "\(runnableCount.formatted()) \(runnableCount == 1 ? "item" : "items")"
        switch kinds {
        case ["trash"]: return "Move \(items) to Trash"
        case ["delete"]: return "Permanently delete \(items)"
        case ["empty-trash"]: return "Empty Trash"
        case ["command"]: return "Run cleanup tools"
        case []: return "No actions to run"
        default: return "Run \(runnableCount.formatted()) actions"
        }
    }

    var recoveryNote: String {
        switch kinds {
        case ["trash"]:
            return "These files move to Trash. Check Removed files for restore options."
        case ["delete"]:
            return "These items will be permanently deleted and cannot be restored from Removed files."
        case ["empty-trash"]:
            return "Emptying Trash permanently deletes its contents."
        case ["command"]:
            return "Cleanup tools change files. Ebb cannot undo their changes."
        case []:
            return "This review has no actions that ebb can run."
        default:
            return kinds.contains("trash")
                ? "Items moved to Trash can be restored. Other actions have no Undo in ebb."
                : "These actions have no Undo in ebb."
        }
    }

    static func completionNote(for result: PlanResult) -> String {
        if hasRestorableItems(in: result) {
            return "See Removed files for restore options. Emptying Trash frees the space used by the trashed items."
        }
        if result.ops.contains(where: { $0.result == "done" && $0.action == "trash" }) {
            return "Items moved to Trash. Open Trash in Finder to see them."
        }
        if result.done == 0 { return "No changes were completed." }
        return "Completed actions are listed above. Permanent actions cannot be undone in ebb."
    }

    static func hasRestorableItems(in result: PlanResult) -> Bool {
        result.ops.contains { OperationReceipt(operation: $0, restored: false).canRestore }
    }
}
