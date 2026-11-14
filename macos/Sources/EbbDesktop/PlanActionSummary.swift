import EbbCore

struct PlanActionSummary {
    let runnableCount: Int
    let movesToTrash: Bool

    init(plan: Plan) {
        var count = 0
        var trashOnly = true
        for item in plan.items where item.blocked == nil && item.action.kind != "manual" {
            count += 1
            trashOnly = trashOnly && item.action.kind == "trash"
        }
        runnableCount = count
        movesToTrash = count > 0 && trashOnly
    }

    var actionTitle: String {
        movesToTrash ? "Move \(runnableCount) \(runnableCount == 1 ? "item" : "items") to Trash" : "Remove selected files"
    }

    var recoveryNote: String {
        movesToTrash ? "These files move to Trash. Restore them from Removed files if needed." : "Trashed files can be restored. Permanent deletion and cleanup tool actions cannot be undone."
    }
}
