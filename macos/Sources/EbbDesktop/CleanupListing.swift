import Combine
import EbbCore

/// Keep one presentation while the workspace is mounted. Review still reads the current store.
@MainActor
final class CleanupListing: ObservableObject {
    private struct Input: Equatable {
        let scope: CleanupReviewScope
        let findings: [FindingView]
        let all: [FindingView]
        let checked: Set<String>
        let matches: Set<String>?
    }

    @MainActor
    final class Rows {
        let selected: [FindingView]
        let summary: [FindingView]
        let listed: [FindingView]
        let groups: [CleanupGroup]
        let visibleIDs: Set<String>?
        private var counts: (checked: Bool, value: CleanupFindingsSummary.Counts)?

        init(selected: [FindingView], summary: [FindingView], listed: [FindingView], searching: Bool) {
            self.selected = selected
            self.summary = summary
            self.listed = listed
            groups = CleanupGroup.grouped(listed)
            visibleIDs = searching ? nil : (selected.isEmpty ? [] : Set(listed.lazy.map(\.id)))
        }

        func totals(checked: Bool) -> CleanupFindingsSummary.Counts {
            if let counts, counts.checked == checked { return counts.value }
            let value = CleanupFindingsSummary.Counts(checked ? selected : summary, visibleIDs: checked ? visibleIDs : nil)
            counts = (checked, value)
            return value
        }
    }

    private var last: (input: Input, rows: Rows)?

    func rows(in store: EbbStore, matches: Set<String>?) -> Rows {
        let state = store.findingsState
        let scope = store.cleanupReviewScope
        let all = scope.showIgnored ? state.all : store.findings
        let input = Input(scope: scope, findings: store.findings, all: all, checked: store.selectedFindings, matches: matches)
        if let last, last.input == input { return last.rows }

        let selected = state.selectedItems(input.findings, ids: input.checked)
        let searching = scope.locationQuery != nil
        let summary = state.showsSelection ? selected : state.visible(all, category: scope.category,
            locationMatches: searching ? matches ?? [] : nil)
        let listed = state.matchingOutcome(summary)
        let rows = Rows(selected: selected, summary: summary, listed: listed, searching: searching && matches == nil)
        last = (input, rows)
        return rows
    }
}
