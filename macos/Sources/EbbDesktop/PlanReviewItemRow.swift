import EbbCore
import SwiftUI

struct PlanReviewItemRow: View {
    let item: PlanItem
    let index: Int
    let appContext: Bool
    let showsSafety: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(String(format: "%02d", index + 1)).font(.system(size: 12, design: .monospaced)).foregroundStyle(EbbTheme.muted).padding(.top, 3)
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(appContext ? URL(fileURLWithPath: item.path).lastPathComponent : item.title ?? URL(fileURLWithPath: item.path).lastPathComponent)
                        .font(.system(size: 15, weight: .semibold)).lineLimit(2).help(item.title ?? item.path)
                    Spacer(minLength: 12)
                    if showsSafety { EbbBadge(text: item.safety, color: item.safety == "regenerable" ? EbbTheme.green : EbbTheme.orange) }
                    Text(DiskFormat.bytes(item.bytes)).font(.system(size: 14, weight: .medium)).monospacedDigit().fixedSize()
                }
                if !appContext || item.action.kind != "trash" {
                    Text(item.action.kind == "trash" ? "Move to Trash" : item.action.kind == "delete" ? "Delete permanently" : item.action.kind == "command" ? "Run the app’s cleanup tool" : "Handle in the app that owns it")
                        .font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                }
                Text(item.path).font(.system(size: 12)).foregroundStyle(EbbTheme.muted).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                if let blocked = item.blocked { Text(blocked).font(.system(size: 13)).foregroundStyle(EbbTheme.orange) }
                ForEach(item.warnings, id: \.self) { Text($0).font(.system(size: 13)).foregroundStyle(EbbTheme.muted) }
                if !item.command.isEmpty { Text(item.command.joined(separator: " ")).font(.system(size: 12, design: .monospaced)) }
                if let hint = item.action.hint { Text(hint).font(.system(size: 13)).foregroundStyle(EbbTheme.muted) }
            }
        }.padding(.vertical, 16)
            .overlay(alignment: .bottom) { Rectangle().fill(EbbTheme.line).frame(height: 0.5) }
    }
}
