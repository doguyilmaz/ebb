import EbbCore
import SwiftUI

struct PlanResultRow: View {
    let operation: EbbCore.Operation
    let reveal: (String) -> Void

    private var outcome: String {
        switch (operation.result, operation.action) {
        case ("done", "trash"): "In the Trash"
        case ("done", "delete"): "Deleted"
        case ("done", "empty-trash"): "Trash emptied"
        case ("done", "command"): "Tool completed"
        case ("done", _): "Completed"
        case ("refused", _): "Kept"
        default: operation.result.capitalized
        }
    }

    var body: some View {
        let presentation = RecordedAppFilePresentation(path: operation.path, context: operation.appContext)
        HStack(alignment: .firstTextBaseline, spacing: PlanReviewColumns.gap) {
            VStack(alignment: .leading, spacing: 7) {
                Text(presentation.title).font(.system(size: 15, weight: .semibold)).lineLimit(2).truncationMode(.middle)
                    .help(presentation.title)
                if let summary = presentation.summary {
                    Text(summary).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(2).help(summary)
                }
                Text(operation.path).font(.system(size: 13)).foregroundStyle(EbbTheme.muted).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                if let error = operation.error, !error.isEmpty { Text(error).font(.system(size: 13)).foregroundStyle(EbbTheme.orange) }
                if operation.logError != nil {
                    Text(operation.trashUrl == nil ? "This action could not be saved to cleanup history." : "History could not be saved. Restore this item in Finder from its Trash location.")
                        .font(.system(size: 13)).foregroundStyle(EbbTheme.orange)
                }
                if operation.logError != nil, let trash = operation.trashUrl {
                    Button("Show in Trash") { reveal(trash) }.font(.system(size: 13))
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Label(outcome, systemImage: operation.result == "done" ? "checkmark.circle" : operation.result == "refused" ? "lock" : "exclamationmark.circle")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(operation.result == "done" ? EbbTheme.green : operation.result == "refused" ? EbbTheme.secondary : EbbTheme.orange)
                .frame(width: PlanReviewColumns.actionWidth, alignment: .leading)
            Text(DiskFormat.bytes(operation.bytes)).font(.system(size: 14, weight: .medium)).monospacedDigit()
                .frame(width: PlanReviewColumns.sizeWidth, alignment: .trailing)
        }.padding(.vertical, 14).overlay(alignment: .bottom) { Rectangle().fill(EbbTheme.line).frame(height: 0.5) }
    }
}
