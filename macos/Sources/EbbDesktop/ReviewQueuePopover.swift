import EbbCore
import SwiftUI

struct ReviewQueuePopover: View {
    @ObservedObject var store: EbbStore
    @FocusState private var refreshFocused: Bool
    @State private var showsDetails = false
    private let refreshOnAppear: Bool

    init(store: EbbStore, refreshOnAppear: Bool = true) {
        self.store = store; self.refreshOnAppear = refreshOnAppear
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Saved reviews").font(.system(size: 17, weight: .semibold))
                Spacer()
                Button { Task { await store.refreshReviews(clearActionError: true) } } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.clockwise").accessibilityHidden(true)
                        Text("Refresh").underline(refreshFocused)
                    }.font(.system(size: 12)).padding(.horizontal, 6).padding(.vertical, 4)
                        .background(refreshFocused ? EbbTheme.selected : .clear, in: RoundedRectangle(cornerRadius: 5))
                }.help("Refresh reviews").buttonStyle(.plain).focused($refreshFocused).modifier(QuietFocusStyle())
                    .disabled(store.reviewQueuePhase.isLoading)
            }
            Text("Return to a prepared cleanup, or discard its review without changing files.")
                .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                if let error = store.reviewQueueError {
                    Text(store.reviewQueueActionError == nil ? "Couldn’t refresh saved reviews" : "Couldn’t open this review")
                        .foregroundStyle(EbbTheme.orange).lineLimit(1)
                    Spacer(minLength: 4)
                    Button("Details") { showsDetails = true }.buttonStyle(.borderless)
                        .popover(isPresented: $showsDetails) { ReviewQueueDetailsView(message: error) }
                } else if store.reviewQueuePhase.isLoading {
                    ProgressView().controlSize(.mini)
                    Text("Checking saved reviews…").foregroundStyle(EbbTheme.muted)
                }
                if store.reviewQueueError == nil { Spacer(minLength: 0) }
            }.font(.system(size: 12)).frame(height: 24)
            WorkspaceScrollView {
                if store.reviews.isEmpty {
                    VStack(spacing: 6) {
                        Text(store.reviewQueuePhase == .ready ? "No saved reviews." : store.reviewQueuePhase.error == nil ? "Prepared cleanups appear here." : "Reviews aren’t available right now.")
                            .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                        if store.reviewQueuePhase.error != nil {
                            Text("You can keep using ebb.").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                        }
                    }.frame(maxWidth: .infinity, minHeight: 76)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(store.reviews) { review in
                            ReviewQueueRow(review: review) {
                                store.reviewAfterPopover = review
                                store.showReviews = false
                            }.disabled(!review.canOpen || store.working)
                        }
                    }
                }
            }.frame(height: store.reviews.isEmpty ? 76 : min(340, CGFloat(store.reviews.count) * 92))
            Text("Reviews expire 10 minutes after preparation.").font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
        }.padding(20).frame(width: 420).foregroundStyle(EbbTheme.ink).background(EbbTheme.panel)
            .modifier(PopoverInitialFocusReset())
            .task { if refreshOnAppear { await store.refreshReviews() } }
    }
}
