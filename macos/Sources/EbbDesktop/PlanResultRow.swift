import EbbCore
import SwiftUI

struct PlanResultRow: View {
    let operation: EbbCore.Operation
    let reveal: (String) -> Void
    var trashResultsFocus: FocusState<String?>.Binding? = nil
    var openReceipt: (() -> Void)? = nil
    var receiptUnavailable = false
    var seeTrashResults: (() -> Void)? = nil

    nonisolated static func recovery(for operation: EbbCore.Operation) -> String? {
        guard operation.result == "done" else { return nil }
        switch operation.action {
        case "trash": return OperationReceipt(operation: operation, restored: false).trashLocation == nil ? "Trash location unavailable" : nil
        case "delete", "empty-trash", "command": return "Cannot be undone"
        default: return nil
        }
    }

    private var outcome: String {
        switch (operation.result, operation.action) {
        case ("done", "trash"): "In the Trash"
        case ("done", "delete"): "Deleted"
        case ("done", "empty-trash"): (operation.trashOutcome?.kept ?? 0) > 0 ? "Reviewed items deleted" : "Trash emptied"
        case ("done", "command"): "Tool completed"
        case ("done", _): "Completed"
        case ("refused", _): "Kept"
        case ("failed", "empty-trash"): "Trash not fully emptied"
        default: operation.result.capitalized
        }
    }

    var body: some View {
        let presentation = OperationReceipt(operation: operation, restored: false)
        HStack(alignment: .firstTextBaseline, spacing: PlanReviewColumns.gap) {
            VStack(alignment: .leading, spacing: 7) {
                Text(presentation.name).font(.system(size: 15, weight: .semibold)).lineLimit(2).truncationMode(.middle)
                    .help(presentation.name)
                if let summary = presentation.appSummary {
                    Text(summary).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(2).help(summary)
                }
                Text(operation.path).font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(2).truncationMode(.middle).textSelection(.enabled).help(operation.path)
                if let error = operation.error, !error.isEmpty, seeTrashResults == nil {
                    Text(error).font(.system(size: 13)).foregroundStyle(EbbTheme.orange)
                }
                if let path = presentation.remainderLocation {
                    Text(path).font(EbbTheme.mono).foregroundStyle(EbbTheme.secondary)
                        .lineLimit(2).truncationMode(.middle).textSelection(.enabled).help(path)
                    Button("Show remainder in Finder") { reveal(path) }
                        .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).accessibilityHint(path)
                }
                if let outcome = operation.trashOutcome {
                    Text(TrashResultDetails.summary(outcome)).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    if let seeTrashResults, let trashResultsFocus {
                        Button("View Trash results", action: seeTrashResults)
                            .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                            .focused(trashResultsFocus, equals: operation.id)
                            .accessibilityHint(operation.path)
                    }
                }
                if presentation.hasReceiptWarning {
                    Text(presentation.trashLocation == nil ? "This action could not be saved to cleanup history." : "History could not be saved. Check the item in Finder.")
                        .font(.system(size: 13)).foregroundStyle(EbbTheme.orange)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 5) {
                Label(outcome, systemImage: operation.result == "done" ? "checkmark.circle" : operation.result == "refused" ? "lock" : "exclamationmark.circle")
                    .font(EbbTheme.caption.weight(.semibold))
                    .foregroundStyle(operation.result == "done" ? EbbTheme.green : operation.result == "refused" ? EbbTheme.secondary : EbbTheme.orange)
                if let trash = presentation.trashLocation {
                    Button("Show in Trash") { reveal(trash) }
                        .font(EbbTheme.caption).buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                        .accessibilityLabel("Show \(presentation.name) in Trash")
                        .accessibilityHint(trash)
                } else if let recovery = Self.recovery(for: operation) {
                    Text(recovery).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                }
                if let openReceipt {
                    let location = presentation.location
                    let label = "View receipt for \(presentation.name)" + (location.isEmpty ? "" : ", \(location)")
                    Button("View receipt", action: openReceipt)
                        .font(EbbTheme.caption).buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                        .disabled(receiptUnavailable)
                        .accessibilityLabel(label)
                        .accessibilityHint(operation.path)
                }
            }.frame(width: PlanReviewColumns.actionWidth, alignment: .leading)
            let size = presentation.sizeLabel
            Text(operation.result == "done" ? size : "—")
                .font(.system(size: 14, weight: .medium)).monospacedDigit()
                .help(operation.result == "done" ? size : "Reviewed size: \(size)")
                .frame(width: PlanReviewColumns.sizeWidth, alignment: .trailing)
        }.padding(.vertical, 14).overlay(alignment: .bottom) { Rectangle().fill(EbbTheme.line).frame(height: 0.5) }
    }
}
