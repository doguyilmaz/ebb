import EbbCore
import Testing
@testable import EbbDesktop

@MainActor
struct CleanupListingTests {
    @Test func selectionAndLocationMatchesRefreshRowsAndTotals() {
        let store = CleanupWorkspaceFixture.store()
        let listing = CleanupListing()
        let initial = listing.rows(in: store, matches: nil)
        store.findingsState.expandedGroups.insert("app-cache")
        #expect(listing.rows(in: store, matches: nil) === initial)
        store.selectedFindings = ["installers"]
        let checked = listing.rows(in: store, matches: nil)
        #expect(checked !== initial)
        #expect(checked.totals(checked: true).reviewable == 1)
        #expect(checked.totals(checked: true).outsideCount == 0)
        store.findingsState.filter = "/SampleDisk/"
        let pending = listing.rows(in: store, matches: nil)
        #expect(pending.visibleIDs == nil)
        #expect(pending.totals(checked: true).outsideCount == 0)
        let missing = listing.rows(in: store, matches: [])
        #expect(missing.totals(checked: true).outsideCount == 1)
        let found = listing.rows(in: store, matches: ["installers"])
        #expect(found.listed.map(\.id) == ["installers"])
        #expect(found.totals(checked: true).outsideCount == 0)
        store.findings = []
        let cleared = listing.rows(in: store, matches: ["installers"])
        #expect(cleared.groups.isEmpty && cleared.selected.isEmpty)
        #expect(cleared.totals(checked: true).reviewable == 0)
    }

    @Test func protectedTargetsAndOutcomeFilterKeepIndependentTotals() {
        let store = EbbStore()
        let fixtures = CleanupWorkspaceFixture.protectedFindings()
        store.findings = [fixtures.mixed, fixtures.kept]
        let listing = CleanupListing()
        let all = listing.rows(in: store, matches: nil)
        #expect(all.totals(checked: false).reviewBytes == fixtures.mixed.reviewBytes)
        store.findingsState.outcome = .kept
        let filtered = listing.rows(in: store, matches: nil)
        #expect(filtered.listed.map(\.id) == [fixtures.kept.id])
        #expect(filtered.totals(checked: false).reviewable == 1)
        store.findingsState.showIgnored = true
        store.findingsState.all = [fixtures.kept]
        let updated = listing.rows(in: store, matches: nil)
        #expect(updated.totals(checked: false).reviewable == 0)
    }
}
