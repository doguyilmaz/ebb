import EbbCore
import SwiftUI

struct ReviewQueueRow: View {
    let review: PendingReview
    let open: () -> Void
    @State private var hovered = false
    @FocusState private var focused: Bool

    var body: some View {
        let copy = ReviewDescription(review: review)
        Button(action: open) {
            HStack(spacing: 12) {
                Image(systemName: review.state == "running" ? "hourglass" : review.approvalOnly ? "person.crop.circle" : "checklist")
                    .font(.system(size: 18)).foregroundStyle(EbbTheme.tide).frame(width: 26)
                VStack(alignment: .leading, spacing: 5) {
                    Text(copy.title).font(.system(size: 14, weight: .semibold)).underline(focused).lineLimit(2).truncationMode(.middle)
                        .fixedSize(horizontal: false, vertical: true).help(copy.title)
                    Text(copy.status).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    Text(copy.source).font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(EbbTheme.muted)
            }.padding(.horizontal, 8).padding(.vertical, 8).contentShape(Rectangle())
                .background(hovered || focused ? EbbTheme.tide.opacity(0.06) : .clear)
        }.buttonStyle(.plain).focused($focused).modifier(QuietFocusStyle()).onHover { hovered = $0 }
            .overlay(alignment: .bottom) { Rectangle().fill(EbbTheme.line).frame(height: 0.5) }
    }
}
