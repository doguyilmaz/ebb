import EbbCore
import Foundation

struct OperationReceipt: Identifiable, Equatable {
    let operation: EbbCore.Operation
    let restored: Bool
    let restoredAt: String?

    init(operation: EbbCore.Operation, restored: Bool, restoredAt: String? = nil) {
        self.operation = operation
        self.restored = restored
        self.restoredAt = restoredAt
    }

    var id: String { operation.id }
    var name: String {
        if operation.path.isEmpty { return actionTitle }
        if operation.action == "empty-trash" {
            let parts = operation.path.split(separator: "/")
            if parts.count >= 3, parts[0] == "Volumes" { return "Trash on \(parts[1])" }
            return "Trash"
        }
        return operation.path == "/" || operation.path == "/System/Volumes/Data" ? "This Mac" : recorded.title
    }
    private var recorded: RecordedAppFilePresentation { .init(path: operation.path, context: operation.appContext) }
    var appSummary: String? { recorded.summary }
    var location: String {
        guard !operation.path.isEmpty else { return "" }
        let parent = (operation.path as NSString).deletingLastPathComponent
        return (parent as NSString).abbreviatingWithTildeInPath
    }
    var hasReceiptWarning: Bool { !(operation.logError ?? "").isEmpty }
    var needsAttention: Bool { operation.result != "done" || hasReceiptWarning || !(operation.error ?? "").isEmpty }
    var canRestore: Bool { trashLocation != nil && !hasReceiptWarning && !operation.path.isEmpty && !(operation.trashIdentity ?? "").isEmpty }
    var canCheckConfiguration: Bool { canRestore && operation.appContext?.role == "application" }
    var showsReviewedSize: Bool { operation.result != "done" || operation.trashOutcome != nil || remainderLocation != nil }
    var remainderLocation: String? {
        guard let path = operation.retainedPath, !path.isEmpty else { return nil }
        return path
    }
    var trashLocation: String? {
        guard operation.action == "trash", operation.result == "done", !restored,
              let path = operation.trashUrl, path.hasPrefix("/") else { return nil }
        return path
    }
    @MainActor var sizeLabel: String {
        operation.trashOutcome?.sizeUnestimated == true ? "Not estimated" : DiskFormat.bytes(operation.bytes)
    }
    var actionTitle: String {
        switch operation.action {
        case "trash": "Moved to Trash"
        case "undo": "Put back"
        case "delete": "Deleted"
        case "empty-trash": (operation.trashOutcome?.kept ?? 0) > 0 && operation.result == "done" ? "Removed reviewed Trash items" : "Emptied the Trash"
        case "command": "Tool cleanup"
        default: operation.action.capitalized
        }
    }
    var statusTitle: String {
        if operation.result == "failed", operation.trashOutcome?.didRemoveItems == true { return "Partially emptied" }
        if operation.result == "failed" { return "Failed" }
        if operation.result == "refused" { return "Not removed" }
        if operation.result != "done" { return operation.result.capitalized }
        return restored ? "Restored" : actionTitle
    }
    var symbol: String {
        if operation.result != "done" { return "exclamationmark.circle" }
        if restored { return "arrow.uturn.backward.circle.fill" }
        switch operation.action {
        case "trash", "empty-trash": return "trash.fill"
        case "command": return "gearshape.fill"
        default: return "doc.fill"
        }
    }

    func matches(_ query: String) -> Bool {
        if operation.path.localizedStandardContains(query) { return true }
        let action = actionTitle, status = statusTitle
        if action.localizedStandardContains(query) || (status != action && status.localizedStandardContains(query)) { return true }
        // Ordinary titles are the last path component, already searched above.
        let customName = operation.appContext != nil || operation.action == "empty-trash" ||
            operation.path == "/" || operation.path == "/System/Volumes/Data"
        return (customName && name.localizedStandardContains(query)) || appSummary?.localizedStandardContains(query) == true ||
            remainderLocation?.localizedStandardContains(query) == true
    }

    func isSavedResult(for planID: String) -> Bool {
        !planID.isEmpty && operation.planId == planID && !id.isEmpty && !hasReceiptWarning
    }

    static func preferredResult(in result: PlanResult) -> OperationReceipt? {
        guard !result.planId.isEmpty else { return nil }
        let saved = result.ops.reversed().lazy.map { OperationReceipt(operation: $0, restored: false) }
            .filter { $0.isSavedResult(for: result.planId) }
        return saved.first(where: \.canRestore) ?? saved.first { $0.remainderLocation != nil } ??
            saved.first(where: \.needsAttention) ?? saved.first
    }
}
