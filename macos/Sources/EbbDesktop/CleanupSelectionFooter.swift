import EbbCore
import SwiftUI

struct CleanupSelectionFooter: View {
    @ObservedObject var store: EbbStore
    let visibleIDs: Set<String>

    var body: some View {
        let selected = store.findings.filter { store.selectedFindings.contains($0.id) && $0.canReview }
        let hidden = selected.filter { !visibleIDs.contains($0.id) }.count
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Text(selected.isEmpty ? "Build your review" : "\(selected.count) selected · \(DiskFormat.bytes(selected.reduce(0) { $0 + $1.bytes }))")
                        .font(.system(size: 14, weight: .semibold)).monospacedDigit().lineLimit(1)
                    if !store.selectedFindings.isEmpty {
                        Button("Clear") { store.selectedFindings.removeAll() }
                            .font(.system(size: 12)).buttonStyle(.borderless)
                            .accessibilityLabel("Clear selection").help("Clear the checked cleanup items, including those outside this filter")
                    }
                }
                Text(hidden > 0 ? "\(hidden) selected outside this filter" : selected.isEmpty ? "Check items to review them together." : "Nothing changes before confirmation.")
                    .font(.system(size: 12)).foregroundStyle(EbbTheme.muted).lineLimit(2)
            }.frame(maxWidth: .infinity, alignment: .leading)
            CleanupReviewButton(store: store, selection: CleanupReviewSelection(selected), title: "Review selected…")
                .buttonStyle(EbbButtonStyle(tone: .primary)).tint(EbbTheme.tide)
        }.padding(.horizontal, 18).frame(height: CleanupWorkspaceMetrics.footerHeight)
    }
}
