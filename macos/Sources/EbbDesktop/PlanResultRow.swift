import EbbCore
import SwiftUI

struct PlanResultRow: View {
    let operation: EbbCore.Operation
    let reveal: (String) -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: operation.result == "done" ? "checkmark.circle" : "exclamationmark.circle")
                .foregroundStyle(operation.result == "done" ? EbbTheme.green : EbbTheme.orange).font(.system(size: 17)).frame(width: 23).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(URL(fileURLWithPath: operation.path).lastPathComponent).font(.system(size: 15, weight: .semibold)).lineLimit(2)
                    Spacer()
                    Text(operation.result == "done" && operation.action == "trash" ? "In the Trash" : operation.result.capitalized)
                        .font(.system(size: 13)).foregroundStyle(operation.result == "done" ? EbbTheme.green : EbbTheme.orange)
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
            }
        }.padding(.vertical, 16).overlay(alignment: .bottom) { Rectangle().fill(EbbTheme.line).frame(height: 0.5) }
    }
}
