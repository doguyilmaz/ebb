import EbbCore
import SwiftUI

struct PlanReviewItemRow: View {
    let item: PlanItem
    let showsSafety: Bool
    var unprocessed = false
    @Binding var detailedPath: String?
    @FocusState private var detailsFocused: Bool
    private var showingDetails: Binding<Bool> {
        Binding(get: { detailedPath == item.path }, set: { detailedPath = $0 ? item.path : nil })
    }

    private var action: String {
        switch item.action.kind {
        case "trash": "Move to Trash"
        case "delete": "Delete permanently"
        case "command": "Run cleanup tool"
        case "empty-trash": "Empty Trash permanently"
        default: "Kept · handle in its app"
        }
    }

    var body: some View {
        let presentation = PlanItemPresentation(item: item)
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: item.blocked != nil || item.action.kind == "manual" ? "lock" : item.action.kind == "command" ? "terminal" : "trash")
                .font(.system(size: 17)).foregroundStyle(EbbTheme.muted).frame(width: 23).padding(.top, 3).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(presentation.title).font(.system(size: 15, weight: .semibold)).lineLimit(2).truncationMode(.middle)
                    Spacer(minLength: 0)
                    if showsSafety { EbbBadge(text: item.safety) }
                    Text(DiskFormat.bytes(item.bytes)).font(.system(size: 14, weight: .medium)).monospacedDigit().fixedSize()
                }
                HStack(spacing: 12) {
                    Text(item.path).font(.system(size: 13)).lineLimit(1).truncationMode(.middle).help(item.path)
                    Spacer(minLength: 0)
                    Button { detailedPath = item.path } label: {
                        Text("Details").font(.system(size: 12)).underline(detailsFocused)
                            .padding(.horizontal, 5).padding(.vertical, 4)
                            .background(detailsFocused ? EbbTheme.selected : .clear, in: RoundedRectangle(cornerRadius: 5))
                    }.buttonStyle(.plain).focused($detailsFocused).modifier(QuietFocusStyle())
                        .popover(isPresented: showingDetails, arrowEdge: .leading) { PlanItemDetails(item: item).onExitCommand { detailedPath = nil } }
                }.foregroundStyle(EbbTheme.muted)
                Text(unprocessed ? "Not processed · prepare a new review to include this item" : item.blocked.map { "Kept · " + $0 } ?? [presentation.relationship, action].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 13)).foregroundStyle(item.blocked != nil || item.action.kind == "delete" || item.action.kind == "empty-trash" ? EbbTheme.orange : EbbTheme.secondary)
                    .lineLimit(2)
                    .help(item.blocked ?? presentation.relationship ?? action)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(item.warnings, id: \.self) { Text($0).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary) }
                if let hint = item.action.hint { Text(hint).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary) }
                if !item.command.isEmpty { Text(item.command.joined(separator: " ")).font(.system(size: 13, design: .monospaced)).textSelection(.enabled) }
            }
        }.padding(.vertical, 16)
            .overlay(alignment: .bottom) { Rectangle().fill(EbbTheme.line).frame(height: 0.5) }
    }
}
