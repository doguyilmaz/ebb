import EbbCore
import SwiftUI

struct ReviewQueuePopover: View {
    @ObservedObject var store: EbbStore
    @FocusState private var refreshFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Saved reviews").font(.system(size: 17, weight: .semibold))
                Spacer()
                Button { Task { await store.refreshReviews() } } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.clockwise").accessibilityHidden(true)
                        Text("Refresh").underline(refreshFocused)
                    }.font(.system(size: 12)).padding(.horizontal, 6).padding(.vertical, 4)
                        .background(refreshFocused ? EbbTheme.selected : .clear, in: RoundedRectangle(cornerRadius: 5))
                }.help("Refresh reviews").buttonStyle(.plain).focused($refreshFocused).modifier(QuietFocusStyle())
            }
            Text("Return to a prepared cleanup, or discard its review without changing files.")
                .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
            if let error = store.reviewQueueError { Text(error).font(.system(size: 13)).foregroundStyle(EbbTheme.orange) }
            if store.reviews.isEmpty {
                Text("No saved reviews.").font(.system(size: 14)).foregroundStyle(EbbTheme.muted).padding(.vertical, 24)
            } else {
                WorkspaceScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(store.reviews) { review in
                            ReviewQueueRow(review: review) {
                                store.reviewAfterPopover = review
                                store.showReviews = false
                            }.disabled(!review.canOpen || store.working)
                        }
                    }
                }.frame(height: min(340, CGFloat(store.reviews.count) * 92))
            }
            Text("Reviews expire 10 minutes after preparation.").font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
        }.padding(20).frame(width: 420).foregroundStyle(EbbTheme.ink).background(EbbTheme.panel)
            .task { await store.refreshReviews() }
    }
}
