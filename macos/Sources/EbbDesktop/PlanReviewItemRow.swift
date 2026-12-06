import EbbCore
import SwiftUI

enum PlanReviewColumns {
    static let gap: CGFloat = 16
    static let actionWidth: CGFloat = 170
    static let sizeWidth: CGFloat = 100
}

struct PlanReviewItemRow<Details: View>: View {
    let item: PlanItem
    let showsSafety: Bool
    var showsEffect = false
    var unprocessed = false
    var shortLocation: String?
    @ViewBuilder var details: () -> Details

    var body: some View {
        let presentation = PlanItemPresentation(item: item)
        HStack(alignment: .firstTextBaseline, spacing: PlanReviewColumns.gap) {
            VStack(alignment: .leading, spacing: 7) {
                Text(presentation.title).font(.system(size: 15, weight: .semibold))
                    .lineLimit(2).truncationMode(.middle).help(presentation.title)
                HStack(spacing: 8) {
                    if let location = shortLocation ?? presentation.displayLocation {
                        Text(location).font(EbbTheme.caption).lineLimit(1).truncationMode(shortLocation == nil ? .middle : .tail)
                            .help(item.path).accessibilityLabel(shortLocation.map { $0 + ", " + item.path } ?? item.path)
                    }
                    Spacer(minLength: 0)
                    details().font(EbbTheme.caption).fixedSize()
                }.foregroundStyle(EbbTheme.secondary)
                if let context = unprocessed ? "Prepare a new review to include this item." : (item.blocked ?? presentation.relationship) {
                    Text(context).font(EbbTheme.caption).foregroundStyle(item.blocked == nil ? EbbTheme.secondary : EbbTheme.orange)
                        .lineLimit(2).help(context).fixedSize(horizontal: false, vertical: true)
                }
                if let warning = item.warnings.first(where: { !$0.isEmpty }) {
                    let additional = item.warnings.lazy.filter { !$0.isEmpty }.count - 1
                    Label(additional > 0 ? "\(warning) · \(additional.formatted()) more in Details" : warning, systemImage: "exclamationmark.circle")
                        .font(EbbTheme.caption)
                        .foregroundStyle(EbbTheme.orange).lineLimit(2).help(warning)
                }
                if let hint = item.action.hint {
                    Text(hint).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(2).help(hint)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 5) {
                Text(unprocessed ? "Not processed" : presentation.actionTitle)
                    .font(EbbTheme.caption.weight(.semibold))
                    .foregroundStyle(!unprocessed && item.blocked == nil && ["delete", "empty-trash"].contains(item.action.kind) ? EbbTheme.orange : EbbTheme.ink)
                    .lineLimit(2)
                if (showsEffect || !item.trashContents.isEmpty), !unprocessed {
                    Text(presentation.actionEffect).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                }
                if showsSafety { EbbBadge(text: item.safety) }
            }.frame(width: PlanReviewColumns.actionWidth, alignment: .leading)
            Text(presentation.reviewedBytes.map { DiskFormat.bytes($0) } ?? "Not estimated").font(.system(size: 14, weight: .medium)).monospacedDigit()
                .frame(width: PlanReviewColumns.sizeWidth, alignment: .trailing)
        }.padding(.vertical, 14)
            .overlay(alignment: .bottom) { Rectangle().fill(EbbTheme.line).frame(height: 0.5) }
    }
}
