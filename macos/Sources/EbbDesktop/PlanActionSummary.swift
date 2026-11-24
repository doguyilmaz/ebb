import EbbCore

struct PlanActionSummary {
    let runnableCount: Int
    private let kinds: Set<String>

    var movesToTrash: Bool { kinds == ["trash"] }
    var needsCaution: Bool { runnableCount > 0 && !movesToTrash }

    init(plan: Plan) {
        var count = 0
        var kinds: Set<String> = []
        for item in plan.items where item.blocked == nil && item.action.kind != "manual" {
            count += 1
            kinds.insert(item.action.kind)
        }
        runnableCount = count
        self.kinds = kinds
    }

    var actionTitle: String {
        let items = "\(runnableCount.formatted()) \(runnableCount == 1 ? "item" : "items")"
        switch kinds {
        case ["trash"]: return "Move \(items) to Trash"
        case ["delete"]: return "Permanently delete \(items)"
        case ["empty-trash"]: return "Empty Trash"
        case ["command"]: return "Run cleanup tools"
        case []: return "No actions to run"
        default: return "Run reviewed actions"
        }
    }

    var recoveryNote: String {
        switch kinds {
        case ["trash"]:
            return "These files move to Trash. Restore them from Removed files if needed."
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
}
