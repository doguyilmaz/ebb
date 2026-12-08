import EbbCore
import Foundation

struct PlanItemPresentation {
    let item: PlanItem
    var keeperRecordIsConsistent = true

    private var recorded: RecordedAppFilePresentation { .init(path: item.path, context: item.appContext) }
    var title: String {
        if item.action.kind == "empty-trash" { return item.title.flatMap { $0.isEmpty ? nil : $0 } ?? "Trash" }
        if item.path.hasPrefix("/"), !recorded.title.isEmpty { return recorded.title }
        if let title = item.title, !title.isEmpty { return title }
        return item.path.isEmpty ? "Cleanup item" : item.path
    }
    var relationship: String? { recorded.relationship }

    var displayLocation: String? {
        guard !item.path.isEmpty, item.path != title else { return nil }
        guard item.path.hasPrefix("/"), title == (item.path as NSString).lastPathComponent else { return item.path }
        let parent = (item.path as NSString).deletingLastPathComponent as NSString
        return parent.abbreviatingWithTildeInPath
    }

    var reviewedBytes: UInt64? {
        if item.action.kind == "empty-trash", item.blocked == nil, !item.trashSizeScoped,
           item.trashContents.contains(where: { $0.keptReason != nil }) { return nil }
        return item.bytes
    }

    var actionTitle: String {
        if item.blocked != nil { return "Kept" }
        switch item.action.kind {
        case "trash": return "Move to Trash"
        case "delete": return "Delete permanently"
        case "command": return "Run cleanup tool"
        case "empty-trash": return item.trashContents.isEmpty ? "Empty Trash permanently" : "Delete reviewed items"
        case "manual": return "Manual action"
        default: return "Other action"
        }
    }

    var actionEffect: String {
        if item.blocked != nil { return "Left in place" }
        switch item.action.kind {
        case "trash": return item.action.unload ? "Restores the file only" : "Uses space in Trash"
        case "delete", "command": return "Cannot be undone"
        case "empty-trash":
            guard !item.trashContents.isEmpty else { return "Permanent · No Undo" }
            let kept = item.trashContents.lazy.filter { $0.keptReason != nil }.count
            return "\((item.trashContents.count - kept).formatted()) to delete · \(kept.formatted()) to keep"
        case "manual": return "Left in place"
        default: return "Check the details"
        }
    }

    var keeperPath: String? {
        guard keeperRecordIsConsistent, let path = item.duplicateKeeperPath, path.hasPrefix("/"), !path.utf8.elementsEqual(item.path.utf8) else { return nil }
        return path
    }

    var detailFields: [(String, String)] {
        var fields: [(String, String)] = []
        if !item.path.isEmpty { fields.append((item.path.hasPrefix("/") ? "Location" : "Target", item.path)) }
        if let keeperPath { fields.append(("Selected keeper", keeperPath)) }
        return fields + additionalFields
    }

    var additionalFields: [(String, String)] {
        var fields: [(String, String)] = []
        if let context = item.appContext {
            fields.append(("Application", context.name))
            if context.role == "data", context.relation == "recent-documents" {
                fields.append(("Effect", "Removes this saved recent-document list; documents stay in place. The list may be recreated."))
            }
            if context.relation == "container-metadata", let identifier = context.identifier {
                fields.append(("Recorded identifier", identifier))
            }
            if context.relation == "native-host", let program = context.program {
                fields.append(("Connects to", program))
            }
            if let label = context.serviceLabel, !label.isEmpty {
                fields.append(("Service label", label))
                if let program = context.program { fields.append(("Configured program", program)) }
            }
        }
        if let reason = item.blocked { fields.append(("Kept because", reason)) }
        if let hint = item.action.hint { fields.append(("Action guidance", hint)) }
        fields.append(contentsOf: item.warnings.map { ("Warning", $0) })
        if !item.command.isEmpty { fields.append(("Command", item.command.joined(separator: " "))) }
        return fields.filter { !$0.1.isEmpty }
    }
}
