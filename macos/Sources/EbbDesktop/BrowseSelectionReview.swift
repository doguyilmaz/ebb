import SwiftUI

struct BrowseSelectionReview: View {
    @ObservedObject var store: EbbStore

    var body: some View {
        let paths = store.selectedPaths.count
        let findings = store.selectedFindings.count
        let parts = [
            paths > 0 ? "\(paths.formatted()) from Browse" : nil,
            findings > 0 ? "\(findings.formatted()) \(findings == 1 ? "suggestion" : "suggestions")" : nil
        ].compactMap { $0 }
        let scope = parts.joined(separator: " · ")
        VStack(alignment: .trailing, spacing: 1) {
            Text(scope).font(EbbTheme.caption).monospacedDigit()
                .foregroundStyle(EbbTheme.secondary).lineLimit(1)
                .frame(height: 15).help(scope).accessibilityHidden(true)
            Button("Review selection…", action: openReview)
            .font(.system(size: 13, weight: .medium))
            .buttonStyle(EbbButtonStyle(tone: .primary))
            .fixedSize()
            .disabled(parts.isEmpty || store.client == nil || store.working || store.reviewPlan != nil)
            .help("See the selected items and each proposed action before confirming.")
            .accessibilityValue(scope)
            .accessibilityIdentifier("browse.review-selection")
        }
    }

    private func openReview() {
        guard let client = store.client else { return }
        let request = store.cleanupSelection
        Task {
            guard store.client === client, store.section == .explore, store.expandedChart == nil,
                  store.cleanupSelection == request, store.reviewPlan == nil else { return }
            await store.plan(request)
        }
    }
}
