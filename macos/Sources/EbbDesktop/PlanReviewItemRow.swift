import EbbCore
import SwiftUI

enum PlanReviewColumns {
    static let gap: CGFloat = 16
    static let actionWidth: CGFloat = 170
    static let sizeWidth: CGFloat = 100
}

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
        case "manual": "Handle in its app"
        default: "Other action"
        }
    }

    var body: some View {
        let presentation = PlanItemPresentation(item: item)
        HStack(alignment: .firstTextBaseline, spacing: PlanReviewColumns.gap) {
            VStack(alignment: .leading, spacing: 7) {
                Text(presentation.title).font(.system(size: 15, weight: .semibold))
                    .lineLimit(2).truncationMode(.middle).help(presentation.title)
                HStack(spacing: 12) {
                    Text(item.path).font(.system(size: 13)).lineLimit(1).truncationMode(.middle)
                        .help(item.path).accessibilityLabel(item.path)
                    Spacer(minLength: 0)
                    Button { detailedPath = item.path } label: {
                        Text("Details").font(.system(size: 12)).underline(detailsFocused)
                            .padding(.horizontal, 5).padding(.vertical, 4)
                            .background(detailsFocused ? EbbTheme.selected : .clear, in: RoundedRectangle(cornerRadius: 5))
                    }.buttonStyle(.plain).focused($detailsFocused).modifier(QuietFocusStyle())
                        .popover(isPresented: showingDetails, arrowEdge: .leading) { PlanItemDetails(item: item).onExitCommand { detailedPath = nil } }
                }.foregroundStyle(EbbTheme.muted)
                if let context = unprocessed ? "Prepare a new review to include this item." : (item.blocked ?? presentation.relationship) {
                    Text(context).font(.system(size: 13)).foregroundStyle(item.blocked == nil ? EbbTheme.secondary : EbbTheme.orange)
                        .lineLimit(2).help(context).fixedSize(horizontal: false, vertical: true)
                }
                ForEach(item.warnings, id: \.self) { Text($0).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary) }
                if let hint = item.action.hint { Text(hint).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary) }
                if !item.command.isEmpty { Text(item.command.joined(separator: " ")).font(.system(size: 13, design: .monospaced)).textSelection(.enabled) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 7) {
                Text(unprocessed ? "Not processed" : item.blocked == nil ? action : "Kept")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(item.blocked != nil || item.action.kind == "delete" || item.action.kind == "empty-trash" ? EbbTheme.orange : EbbTheme.ink)
                    .lineLimit(2)
                if showsSafety { EbbBadge(text: item.safety) }
            }.frame(width: PlanReviewColumns.actionWidth, alignment: .leading)
            Text(DiskFormat.bytes(item.bytes)).font(.system(size: 14, weight: .medium)).monospacedDigit()
                .frame(width: PlanReviewColumns.sizeWidth, alignment: .trailing)
        }.padding(.vertical, 14)
            .overlay(alignment: .bottom) { Rectangle().fill(EbbTheme.line).frame(height: 0.5) }
    }
}
