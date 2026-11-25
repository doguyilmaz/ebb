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
        let partial = result.ops.lazy.filter { $0.result == "failed" && $0.trashOutcome?.didRemoveItems == true }.count
        return [
            Self(title: "In Trash", count: trashed),
            Self(title: "Completed", count: max(0, result.done - trashed)),
            Self(title: "Kept", count: result.refused + result.manual, tone: .kept),
            Self(title: "Partial", count: partial, tone: .caution),
            Self(title: "Failed", count: max(0, result.failed - partial), tone: .caution),
            Self(title: "Unprocessed", count: result.unprocessed, tone: .caution)
        ].filter { $0.count > 0 }
    }
}

struct PlanActionSummary {
    let runnableCount: Int
    let tallies: [PlanReviewTally]
    let itemIndices: [PlanReviewAction: [Int]]
    let uniformSafety: String?
    private let deleteCount: Int
    private let kinds: Set<String>

    var movesToTrash: Bool { kinds == ["trash"] }
    var needsCaution: Bool { runnableCount > 0 && !movesToTrash }

    init(plan: Plan) {
        var kinds: Set<String> = []
        var itemIndices: [PlanReviewAction: [Int]] = [:]
        var deleteCount = 0
        for (index, item) in plan.items.enumerated() {
            let action = PlanReviewAction(item: item)
            itemIndices[action, default: []].append(index)
            if action != .kept {
                kinds.insert(item.action.kind)
                if item.action.kind == "delete" { deleteCount += 1 }
            }
        }
        self.itemIndices = itemIndices
        self.kinds = kinds
        self.deleteCount = deleteCount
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
            return "Files in Trash still use disk space. Check Removed files for restore options."
        case ["delete"]:
            return "These items will be permanently deleted and cannot be restored from Removed files."
        case ["empty-trash"]:
            return "Emptying Trash permanently deletes its existing contents."
        case ["command"]:
            return "Cleanup tools change files. Ebb cannot undo their changes."
        case []:
            return "This review has no actions that ebb can run."
        default:
            var consequences: [String] = []
            if deleteCount == 1 { consequences.append("1 item will be permanently deleted.") }
            else if deleteCount > 1 { consequences.append("\(deleteCount.formatted()) items will be permanently deleted.") }
            if kinds.contains("empty-trash") {
                consequences.append(kinds.contains("trash") ? "Existing Trash contents are permanently deleted first." : "Emptying Trash is permanent.")
            }
            if kinds.contains("trash") { consequences.append("Newly trashed files are restorable and still use space.") }
            let remaining = kinds.subtracting(["delete", "empty-trash", "trash"])
            if remaining == ["command"] { consequences.append("Cleanup tools have no Undo in ebb.") }
            else if !remaining.isEmpty { consequences.append("Other actions have no Undo in ebb.") }
            return consequences.joined(separator: " ")
        }
    }

    var acknowledgement: String {
        if deleteCount > 0 || kinds.contains("empty-trash") {
            return "I understand that ebb cannot undo permanent deletion."
        }
        if needsCaution { return "I reviewed the actions that ebb cannot undo." }
        return "I reviewed these items and understand the proposed actions."
    }

    static func completionNote(for result: PlanResult) -> String {
        if result.ops.contains(where: { $0.trashOutcome != nil && $0.result != "done" }) {
            return "Open Trash results to see what was deleted and what still needs review."
        }
        if result.ops.contains(where: { $0.action == "empty-trash" && $0.result == "failed" }) {
            return "Trash could not be fully emptied. Check what remains before preparing another review."
        }
        if hasRestorableItems(in: result) {
            return "See Removed files for restore options. Emptying Trash frees the space used by the trashed items."
        }
        if result.ops.contains(where: { $0.result == "done" && $0.action == "trash" }) {
            return "These files still use disk space in Trash. Open Trash in Finder to see them."
        }
        if result.done == 0 { return "No changes were completed." }
        return "Completed actions are listed above. Permanent actions cannot be undone in ebb."
    }

    static func hasRestorableItems(in result: PlanResult) -> Bool {
        result.ops.contains { OperationReceipt(operation: $0, restored: false).canRestore }
    }
}
