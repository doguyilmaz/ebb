import EbbCore

struct PlanReviewTally: Equatable, Sendable {
    enum Tone: Sendable {
        case action, kept, caution
    }

    let title: String
    let count: Int
    var tone: Tone = .action
    var action: PlanReviewAction? = nil
    var outcome: PlanReviewOutcome? = nil

    static func completed(_ result: PlanResult) -> [Self] {
        var trashed = 0
        var partial = 0
        for operation in result.ops {
            switch PlanReviewOutcome(operation: operation) {
            case .trashed: trashed += 1
            case .partial: partial += 1
            default: break
            }
        }
        let counts: [(PlanReviewOutcome, Int)] = [
            (.trashed, trashed), (.completed, max(0, result.done - trashed)),
            (.kept, result.refused + result.manual), (.partial, partial),
            (.failed, max(0, result.failed - partial)), (.unprocessed, result.unprocessed)
        ]
        return counts.compactMap { outcome, count in
            guard count > 0 else { return nil }
            return Self(title: outcome.title, count: count, tone: outcome.tone, outcome: outcome)
        }
    }
}

struct PlanActionSummary {
    struct RecoveryEffect {
        let message: String
        let symbol: String
        var caution = true
    }

    struct HiddenActions: Equatable {
        let total: Int
        let permanent: Int
        let withoutUndo: Int

        var blocksConfirmation: Bool { withoutUndo > 0 }
    }

    let runnableCount: Int
    let tallies: [PlanReviewTally]
    let itemIndices: [PlanReviewAction: [Int]]
    let groupSizes: PlanReviewGroupSizes
    let uniformSafety: String?
    private let deleteCount: Int
    private let kinds: Set<String>

    var movesToTrash: Bool { kinds == ["trash"] }
    var needsCaution: Bool { runnableCount > 0 && !movesToTrash }

    func actionsOutsideSearch(_ filter: PlanReviewFilter?) -> HiddenActions? {
        guard let filter else { return nil }
        func hidden(_ action: PlanReviewAction) -> Int {
            (itemIndices[action]?.count ?? 0) - (filter.groups[action]?.count ?? 0)
        }
        let permanent = hidden(.permanent)
        let withoutUndo = permanent + hidden(.tool) + hidden(.other)
        let total = hidden(.trash) + withoutUndo
        return total > 0 ? HiddenActions(total: total, permanent: permanent, withoutUndo: withoutUndo) : nil
    }

    init(plan: Plan) {
        var kinds: Set<String> = []
        var itemIndices: [PlanReviewAction: [Int]] = [:]
        var groupSizes = PlanReviewGroupSizes()
        var deleteCount = 0
        for (index, item) in plan.items.enumerated() {
            let action = PlanReviewAction(item: item)
            itemIndices[action, default: []].append(index)
            groupSizes.add(item.bytes, for: action)
            if action != .kept {
                kinds.insert(item.action.kind)
                if item.action.kind == "delete" { deleteCount += 1 }
            }
        }
        self.itemIndices = itemIndices
        self.groupSizes = groupSizes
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
        default: return "Run \(runnableCount.formatted()) \(runnableCount == 1 ? "action" : "actions")"
        }
    }

    var recoveryNote: String? {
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
            return kinds.count == 1 ? "Other actions have no Undo in ebb." : nil
        }
    }

    var mixedRecoveryEffects: [RecoveryEffect] {
        guard kinds.count > 1 else { return [] }
        var effects: [RecoveryEffect] = []
        if kinds.contains("empty-trash") {
            let message = kinds.contains("trash") ? "Existing Trash contents are permanently deleted first." : "Emptying Trash is permanent."
            effects.append(.init(message: message, symbol: "trash"))
        }
        if deleteCount > 0 {
            let subject = deleteCount == 1 ? "1 item" : "\(deleteCount.formatted()) items"
            effects.append(.init(message: "\(subject) will be permanently deleted.", symbol: "exclamationmark.triangle"))
        }
        if kinds.contains("trash") {
            effects.append(.init(message: "Newly trashed files are restorable and still use space.",
                                 symbol: "arrow.uturn.backward", caution: false))
        }
        switch kinds.subtracting(["delete", "empty-trash", "trash"]) {
        case []: break
        case ["command"]:
            effects.append(.init(message: "Cleanup tools have no Undo in ebb.", symbol: "wrench.and.screwdriver"))
        case let remaining where remaining.contains("command"):
            effects.append(.init(message: "Cleanup tools and other actions have no Undo in ebb.", symbol: "wrench.and.screwdriver"))
        default:
            effects.append(.init(message: "Other actions have no Undo in ebb.", symbol: "exclamationmark.circle"))
        }
        return effects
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
            let hasLocation = result.ops.contains { OperationReceipt(operation: $0, restored: false).trashLocation != nil }
            return hasLocation ? "Files in Trash still use disk space. Use Show in Trash to find an item in Finder." :
                "Files in Trash still use disk space. The recorded Trash locations are unavailable."
        }
        if result.done == 0 { return "No changes were completed." }
        return "Completed actions are listed above. Permanent actions cannot be undone in ebb."
    }

    static func hasRestorableItems(in result: PlanResult) -> Bool {
        OperationReceipt.preferredResult(in: result)?.canRestore == true
    }
}
