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

        var hidesAllActions = false
        var helperStops = 0

        var blocksConfirmation: Bool { withoutUndo > 0 || hidesAllActions || helperStops > 0 }
    }

    let runnableCount: Int
    let tallies: [PlanReviewTally]
    let itemIndices: [PlanReviewAction: [Int]]
    let groupSizes: PlanReviewGroupSizes
    let uniformSafety: String?
    let sizeIsKnown: Bool
    private let trashToDelete: Int
    private let trashToKeep: Int
    private let hasRecordedTrashScope: Bool
    private let helperStops: Int
    private let deleteCount: Int
    private let kinds: Set<String>

    var movesToTrash: Bool { kinds == ["trash"] }
    var hasPermanentAction: Bool { deleteCount > 0 || kinds.contains("empty-trash") }
    var needsCaution: Bool { runnableCount > 0 && (!movesToTrash || helperStops > 0) }

    func actionsOutsideSearch(_ filter: PlanReviewFilter?) -> HiddenActions? {
        guard let filter else { return nil }
        func hidden(_ action: PlanReviewAction) -> Int {
            (itemIndices[action]?.count ?? 0) - (filter.groups[action]?.count ?? 0)
        }
        let permanent = hidden(.permanent)
        let withoutUndo = permanent + hidden(.tool) + hidden(.other)
        let total = hidden(.trash) + withoutUndo
        return total > 0 ? HiddenActions(total: total, permanent: permanent, withoutUndo: withoutUndo,
                                         hidesAllActions: total == runnableCount, helperStops: helperStops - filter.helperStops) : nil
    }

    init(plan: Plan) {
        var kinds: Set<String> = []
        var itemIndices: [PlanReviewAction: [Int]] = [:]
        var groupSizes = PlanReviewGroupSizes()
        var helperStops = 0
        var deleteCount = 0
        var trashToDelete = 0, trashToKeep = 0
        var missingTrashScope = false
        for (index, item) in plan.items.enumerated() {
            let action = PlanReviewAction(item: item)
            itemIndices[action, default: []].append(index)
            groupSizes.add(PlanItemPresentation(item: item).reviewedBytes, for: action)
            if item.action.kind == "empty-trash" {
                if item.blocked != nil {
                    trashToKeep += item.trashContents.count
                } else if item.trashContents.isEmpty {
                    missingTrashScope = true
                } else {
                    let kept = item.trashContents.lazy.filter { $0.keptReason != nil }.count
                    trashToKeep += kept
                    trashToDelete += item.trashContents.count - kept
                }
            }
            if action == .trash && item.action.unload { helperStops += 1 }
            if action != .kept {
                kinds.insert(item.action.kind)
                if item.action.kind == "delete" { deleteCount += 1 }
            }
        }
        sizeIsKnown = !groupSizes.hasUnknownSize
        self.trashToDelete = trashToDelete
        self.trashToKeep = trashToKeep
        hasRecordedTrashScope = !missingTrashScope && trashToDelete > 0
        self.itemIndices = itemIndices
        self.groupSizes = groupSizes
        self.kinds = kinds
        self.deleteCount = deleteCount
        self.helperStops = helperStops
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
        case ["empty-trash"]:
            return hasRecordedTrashScope ? "Delete \(trashToDelete.formatted()) Trash \(trashToDelete == 1 ? "item" : "items")" : "Empty Trash"
        case ["command"]: return "Run cleanup tools"
        case []: return "No actions to run"
        case ["delete", "trash"]:
            let trash = itemIndices[.trash]?.count ?? 0
            return "Delete \(deleteCount.formatted()) and move \(trash.formatted()) to Trash"
        default: return "Clean up \(items)"
        }
    }

    var recoveryNote: String? {
        switch kinds {
        case ["trash"]:
            if helperStops > 0 { return helperRecovery }
            return "Files in Trash still use disk space. Check Removed files for restore options."
        case ["delete"]:
            return "These items will be permanently deleted and cannot be restored from Removed files."
        case ["empty-trash"]:
            if hasRecordedTrashScope && trashToKeep > 0 {
                return "\(trashToKeep.formatted()) \(trashToKeep == 1 ? "item stays" : "items stay") in Trash. Deletion is permanent."
            }
            return "Emptying Trash permanently deletes the items included in this review."
        case ["command"]:
            return "Cleanup tools change files. Their changes cannot be undone."
        case []:
            return "Nothing here can be removed. The reason is shown under each item."
        default:
            return kinds.count == 1 ? "These actions cannot be undone." : nil
        }
    }

    private var helperRecovery: String {
        helperStops == 1 ? "Ebb stops the helper if it’s loaded. Restoring its file won’t restart it." :
            "Ebb stops the loaded helpers in this review. Restoring their files won’t restart them."
    }

    var mixedRecoveryEffects: [RecoveryEffect] {
        guard kinds.count > 1 else { return [] }
        var effects: [RecoveryEffect] = []
        if kinds.contains("empty-trash") {
            let message: String
            if hasRecordedTrashScope {
                let verb = kinds.contains("trash") ? "First delete" : "Delete"
                let kept = trashToKeep > 0 ? " Keep \(trashToKeep.formatted())." : ""
                message = "\(verb) \(trashToDelete.formatted()) from Trash permanently.\(kept)"
            } else {
                message = kinds.contains("trash") ? "Reviewed Trash items are permanently deleted first." : "Reviewed Trash items are permanently deleted."
            }
            effects.append(.init(message: message, symbol: "trash"))
        }
        if deleteCount > 0 {
            let subject = deleteCount == 1 ? "1 item" : "\(deleteCount.formatted()) items"
            effects.append(.init(message: "\(subject) will be permanently deleted.", symbol: "exclamationmark.triangle"))
        }
        if let count = itemIndices[.trash]?.count {
            let subject = count == 1 ? "1 item moves" : "\(count.formatted()) items move"
            let message = helperStops > 0 ? "\(subject) to Trash. Loaded helpers stop. Undo restores files only." :
                "\(count.formatted()) to Trash · Uses space · Restore in Removed files"
            effects.append(.init(message: message, symbol: "tray.and.arrow.down", caution: helperStops > 0))
        }
        switch kinds.subtracting(["delete", "empty-trash", "trash"]) {
        case []: break
        case ["command"]:
            effects.append(.init(message: "Cleanup tools cannot be undone.", symbol: "wrench.and.screwdriver"))
        case let remaining where remaining.contains("command"):
            effects.append(.init(message: "Cleanup tools and other actions cannot be undone.", symbol: "wrench.and.screwdriver"))
        default:
            effects.append(.init(message: "Other actions cannot be undone.", symbol: "exclamationmark.circle"))
        }
        return effects
    }

    var acknowledgement: String {
        if hasPermanentAction {
            return "I understand that permanent deletion cannot be undone."
        }
        if movesToTrash && helperStops > 0 { return "I reviewed the background helper changes." }
        if needsCaution { return "I reviewed the actions that cannot be undone." }
        return "I reviewed these items and understand the proposed actions."
    }

    @MainActor static func outcomeHeadline(for result: PlanResult) -> String? {
        var deleted: UInt64 = 0, trashed: UInt64 = 0, estimated = true
        for operation in result.ops where operation.result == "done" {
            if operation.trashOutcome?.sizeUnestimated == true || operation.action == "command" { estimated = false }
            else if operation.action == "trash" { trashed = trashed.addingBytes(operation.bytes) }
            else { deleted = deleted.addingBytes(operation.bytes) }
        }
        var parts: [String] = []
        if estimated {
            switch (deleted > 0, trashed > 0) {
            case (true, true):
                parts = ["\(DiskFormat.bytes(deleted)) deleted. \(DiskFormat.bytes(trashed)) is in Trash until you empty it."]
            case (true, false): parts = ["\(DiskFormat.bytes(deleted)) deleted."]
            case (false, true): parts = ["\(DiskFormat.bytes(trashed)) moved to Trash. Empty Trash to free the space."]
            case (false, false): break
            }
        }
        if let space = result.space {
            let ranTool = result.ops.contains { $0.result == "done" && $0.action == "command" }
            if space.gained <= 0 {
                parts.append(ranTool ? "Free space did not grow. The tool may have had nothing to remove." :
                    "Free space has not grown yet. macOS can release it later.")
            } else if !estimated || Double(space.gained) < Double(deleted) * 0.9 {
                parts.append("Free space grew by \(DiskFormat.bytes(space.gained)).")
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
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
        if result.ops.contains(where: { $0.result == "done" && ($0.trashOutcome?.kept ?? 0) > 0 }) {
            return "Reviewed Trash items were deleted. Protected items stayed in Trash."
        }
        if result.done == 0 { return "No changes were completed." }
        return "Permanent deletions cannot be undone."
    }

    static func hasRestorableItems(in result: PlanResult) -> Bool {
        OperationReceipt.preferredResult(in: result)?.canRestore == true
    }
}
