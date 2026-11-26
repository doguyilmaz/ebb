import SwiftUI

struct DuplicatePlanScopeBar: View {
    let itemCount: Int
    let movesToTrash: Bool
    let keptCount: Int
    let keeperLocation: String?
    let keeperPath: String?
    let bytes: UInt64
    let showingKept: Bool
    let disabled: Bool
    let focus: FocusState<Bool?>.Binding
    let select: (Bool) -> Void

    var body: some View {
        HStack(spacing: 12) {
            scope(kept: false, count: itemCount, title: movesToTrash ? "To Trash" : "In review",
                  caption: movesToTrash ? "Moves after confirmation" : "Proposed actions",
                  symbol: movesToTrash ? "trash" : "list.bullet")
            scope(kept: true, count: keptCount, title: "Stay in place",
                  caption: keeperLocation ?? "Kept copies and their locations", symbol: "checkmark.circle")
            WorkspaceDivider(axis: .vertical).frame(height: 38)
            VStack(alignment: .trailing, spacing: 3) {
                Text(DiskFormat.bytes(bytes)).font(EbbTheme.number).monospacedDigit()
                Text(movesToTrash ? "Size going to Trash" : "Planned item size")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            }
            .frame(width: 136, alignment: .trailing)
            .accessibilityElement(children: .combine)
        }
        .padding(.horizontal, 10)
        .padding(.trailing, 6)
        .frame(height: 66)
        .modifier(StorageWorkspacePanel())
    }

    @ViewBuilder private func scope(kept: Bool, count: Int, title: String, caption: String, symbol: String) -> some View {
        let selected = showingKept == kept
        let button = Button { select(kept) } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 15, weight: .medium))
                    .foregroundStyle(selected ? EbbTheme.tide : EbbTheme.secondary)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(EbbTheme.body.weight(.semibold))
                    Text(caption).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 0)
                Text(count.formatted()).font(EbbTheme.heading).monospacedDigit()
                    .fixedSize()
            }
            .foregroundStyle(EbbTheme.ink)
            .padding(.horizontal, 10)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .frame(height: 50)
        }
        .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 7, selected: selected, showsBorder: true,
                                          focused: focus.wrappedValue == kept))
        .focused(focus, equals: kept)
        .modifier(QuietFocusStyle())
        .disabled(disabled)
        .help(kept ? keeperPath ?? caption : caption)
        .accessibilityLabel("\(title), \(count.formatted()) \(count == 1 ? "copy" : "copies")")
        .accessibilityHint(kept ? keeperPath ?? "Show the copies that stay in place." : "Show the proposed actions.")
        .accessibilityValue(selected ? "Selected" : "")
        .accessibilityIdentifier(kept ? "review.duplicates.kept" : "review.duplicates.trash")
        if #available(macOS 12.3, *) {
            button.keyboardShortcut(!kept && showingKept ? .cancelAction : nil)
        } else if !kept && showingKept { button.keyboardShortcut(.cancelAction) }
        else { button }
    }
}
