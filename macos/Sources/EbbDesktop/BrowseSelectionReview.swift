import SwiftUI

struct BrowseSelectionReview: View {
    @ObservedObject var store: EbbStore
    let needsLocation: Bool
    var allowsReview: () -> Bool = { true }

    var body: some View {
        let paths = store.selectedPaths.count
        let findings = store.selectedFindings.count
        let parts = [
            paths > 0 ? "\(paths.formatted()) \(paths == 1 ? "item" : "items")\(findings > 0 ? "" : " selected")" : nil,
            findings > 0 ? "\(findings.formatted()) \(findings == 1 ? "suggestion" : "suggestions")" : nil
        ].compactMap { $0 }
        let scope = parts.isEmpty ? "Nothing selected" : parts.joined(separator: " · ")
        let findingsReady = findings == 0 || store.canReviewCleanupFindings
        HStack(spacing: 10) {
            if !parts.isEmpty {
                Text(scope).font(.system(size: 13)).monospacedDigit()
                    .foregroundStyle(EbbTheme.secondary).lineLimit(1).truncationMode(.middle)
                    .help(scope).accessibilityHidden(true)
            }
            Button(action: openReview) {
                Text(needsLocation ? "Choose location…" : store.resumableSelectionReview != nil ? "Resume review…" : "Remove selected…")
                    .font(.system(size: 13, weight: .medium)).frame(minWidth: 126)
            }
            .buttonStyle(EbbButtonStyle(tone: .primary))
            .fixedSize()
            .disabled((!needsLocation && (parts.isEmpty || !findingsReady || !allowsReview())) ||
                      store.client == nil || store.working || store.reviewPlan != nil)
            .help(needsLocation ? "Choose the location to use current files again." :
                  !findingsReady ? "Refresh the selected cleanup suggestions before reviewing." :
                  allowsReview() ? "See what happens to each selected item. Nothing changes until you confirm." :
                  "Use the live list to review the selected files.")
            .accessibilityValue(scope)
            .accessibilityIdentifier(needsLocation ? "browse.choose-location" : "browse.review-selection")
        }
    }

    private func openReview() {
        if store.currentSavedLocationIssue != nil {
            store.showStoragePicker = true
            return
        }
        guard store.expandedChart == nil, allowsReview(),
              let draft = WorkspaceSelectionReview(store: store, section: .explore) else { return }
        Task {
            guard allowsReview() else { return }
            await draft.open(in: store)
        }
    }
}
