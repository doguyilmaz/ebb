import Testing
import EbbCore
@testable import EbbDesktop

@MainActor
struct CleanupFilterTests {
    @Test func personalFilterKeepsCurrentLegacyAndManagedLabelsTogether() {
        let state = FindingsState()
        state.safety = "user-data"
        let visible = state.visible(CleanupWorkspaceFixture.findings(), category: nil)
        #expect(Set(visible.map(\.id)) == ["personal", "legacy-personal", "system"])
        #expect(visible.reduce(0) { $0 + $1.bytes } == 210)
    }

    @Test func categoryAndQueryApplyToTheSameShownItems() {
        let state = FindingsState()
        let all = CleanupWorkspaceFixture.findings()
        state.filter = "Archive"
        let shown = state.visible(all, category: "app-cache")
        #expect(shown.map(\.id) == ["cache-previews"])
        #expect(shown.reduce(0) { $0 + $1.bytes } == 671_088_640)
        state.safety = "user-data"
        #expect(state.visible(all, category: "app-cache").isEmpty)
    }

    @Test func directReviewContainsOnlyItsEligibleItemsAndNoOtherSelections() throws {
        let store = CleanupWorkspaceFixture.store()
        store.selectedPaths = ["/Users/sample/Documents/keep.txt"]
        store.selectedFindings = ["installers"]
        let selection = CleanupReviewSelection(CleanupWorkspaceFixture.findings().filter { $0.category == "app-cache" })
        #expect(selection.findingIDs == ["cache-downloads", "cache-previews"])
        #expect(selection.request.findingIds == selection.findingIDs)
        #expect(selection.request.paths.isEmpty)
        #expect(selection.request.source == "ui")
        let reopened = PendingReview(plan: Plan(id: "cleanup", created: "2026-11-14T00:00:00Z", expires: "2100-01-01T00:00:00Z", source: try #require(selection.request.source)))
        #expect(!reopened.approvalOnly, "A review created by the app must remain executable when reopened")
        #expect(store.selectedPaths == ["/Users/sample/Documents/keep.txt"])
        #expect(store.selectedFindings == ["installers"])
    }
}
