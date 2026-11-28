import EbbCore
import SwiftUI

struct CleanupSelectionFooter: View {
    @ObservedObject var store: EbbStore
    let selected: [FindingView]
    let scope: CleanupReviewScope
    let visibleIDs: Set<String>
    let showsSelection: Bool
    let availability: CleanupReviewAvailability
    let hasRecordedSuggestions: Bool
    let toggleSelectionView: () -> Void

    var body: some View {
        let hidden = selected.filter { !visibleIDs.contains($0.id) }.count
        let cleanupOnly = !store.selectedPaths.isEmpty && !selected.isEmpty
        let reviewTitle = cleanupOnly ? "Review \(selected.count.formatted()) cleanup \(selected.count == 1 ? "item" : "items")…" :
            hidden > 0 && selected.count > 1 ? "Review all \(selected.count.formatted())…" : "Review selected…"
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Text(selected.isEmpty ? "Nothing selected" : "\(selected.count) selected · \(DiskFormat.bytes(selected.reduce(0) { $0 + $1.reviewBytes }))")
                        .font(.system(size: 14, weight: .semibold)).monospacedDigit().lineLimit(1)
                    if !store.selectedFindings.isEmpty {
                        Button("Clear") { store.selectedFindings.removeAll() }
                            .font(.system(size: 12)).buttonStyle(.borderless)
                            .accessibilityLabel("Clear cleanup selection").help("Clear the checked cleanup items, including those outside this filter")
                    }
                }
                HStack(spacing: 8) {
                    if showsSelection || !selected.isEmpty {
                        if hidden > 0 { Text("\(hidden) outside filter").foregroundStyle(EbbTheme.muted) }
                        Button(showsSelection ? "Back to filters" : "Show selected", action: toggleSelectionView)
                            .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).fixedSize()
                    } else {
                        Text(availability == .locationUnavailable ? "Items from the saved scan" : "Check items to review them together.")
                            .foregroundStyle(EbbTheme.muted)
                    }
                }.font(.system(size: 12)).lineLimit(2)
                if selected.contains(where: { FindingRemovalPresentation(finding: $0).permanent }) {
                    Label("Includes permanent deletion", systemImage: "trash.slash")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.warning).lineLimit(1)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if availability == .locationUnavailable {
                Button("Choose location…") { store.showStoragePicker = true }
                    .buttonStyle(EbbButtonStyle(tone: .primary)).disabled(store.client == nil || store.working)
            } else if hasRecordedSuggestions && availability == .needsRead {
                Button("Read again") {
                    Task {
                        guard store.section == .findings, !store.working,
                              CleanupReviewAvailability(store: store) == .needsRead else { return }
                        await store.load(force: true)
                    }
                }.buttonStyle(EbbButtonStyle(tone: .primary)).disabled(store.working)
                    .accessibilityIdentifier("cleanup.review.read-again")
                    .help(store.findingsState.read.error ?? "Read the current cleanup suggestions before preparing a review.")
            } else {
                CleanupReviewButton(store: store, selection: CleanupReviewSelection(selected), scope: scope,
                                    title: hasRecordedSuggestions ? availability.waitingTitle ?? reviewTitle : reviewTitle,
                                    checkedIDs: store.selectedFindings)
                    .buttonStyle(EbbButtonStyle(tone: .primary)).disabled(availability != .available)
            }
        }.padding(.horizontal, 18).frame(height: CleanupWorkspaceMetrics.footerHeight)
    }
}
