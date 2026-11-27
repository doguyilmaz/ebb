import EbbCore
import SwiftUI

struct DuplicatePlanScopeBar: View {
    let itemCount: Int
    let movesToTrash: Bool
    let keptCount: Int
    let keeperLocation: String?
    let keeperPath: String?
    var primaryKeeperCount: Int? = nil
    let bytes: UInt64
    var completion: PlanResult? = nil
    let showingKept: Bool
    let disabled: Bool
    let focus: FocusState<Bool?>.Binding
    let select: (Bool) -> Void

    var body: some View {
        HStack(spacing: 12) {
            scope(kept: false, count: itemCount, title: resultTitle, caption: resultCaption,
                  symbol: completion != nil ? "list.bullet" : movesToTrash ? "trash" : "list.bullet")
            scope(kept: true, count: keptCount, title: completion == nil ? "Stay in place" : "Left out of cleanup",
                  caption: keptCaption,
                  symbol: "checkmark.circle")
            WorkspaceDivider(axis: .vertical).frame(height: 38)
            VStack(alignment: .trailing, spacing: 3) {
                Text(DiskFormat.bytes(bytes)).font(EbbTheme.number).monospacedDigit()
                Text(completion != nil ? "Completed item size" : movesToTrash ? "Size going to Trash" : "Planned item size")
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

    private var resultTitle: String { completion != nil ? "Results" : movesToTrash ? "To Trash" : "In review" }

    private var keptCaption: String {
        if let keeperLocation { return keeperLocation }
        if let primaryKeeperCount, primaryKeeperCount < keptCount {
            let title = primaryKeeperCount == 1 ? "keeper" : "keepers"
            return "\(primaryKeeperCount.formatted()) \(title) · \((keptCount - primaryKeeperCount).formatted()) left unchecked"
        }
        return completion == nil ? "Kept copies and their locations" : "Locations from the review"
    }

    private var resultCaption: String {
        guard let completion else { return movesToTrash ? "Moves after confirmation" : "Proposed actions" }
        let tallies = PlanReviewTally.completed(completion)
        return tallies.isEmpty ? "No completed actions" : tallies.map { "\($0.count.formatted()) \($0.title.lowercased())" }.joined(separator: " · ")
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
        .accessibilityHint(kept ? keeperPath ?? caption : caption)
        .accessibilityValue(selected ? "Selected" : "")
        .accessibilityIdentifier(kept ? "review.duplicates.kept" : "review.duplicates.trash")
        if #available(macOS 12.3, *) {
            button.keyboardShortcut(!kept && showingKept ? .cancelAction : nil)
        } else if !kept && showingKept { button.keyboardShortcut(.cancelAction) }
        else { button }
    }
}
