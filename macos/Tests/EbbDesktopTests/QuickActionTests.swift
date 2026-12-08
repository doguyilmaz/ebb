import XCTest
@testable import EbbDesktop

@MainActor
final class QuickActionTests: XCTestCase {
    func testRemovalAndDuplicateTasksOpenTheirOwnModesAfterOtherModesWereUsed() {
        let store = EbbStore()
        store.showAppsPage(.updates)
        WorkspaceQuickAction.apps.perform(in: store)
        XCTAssertEqual(store.section, .apps)
        XCTAssertEqual(store.appsState.page, .library)

        store.showDuplicates(.pdfs)
        WorkspaceQuickAction.duplicates.perform(in: store)
        XCTAssertEqual(store.section, .duplicates)
        XCTAssertEqual(store.duplicateMode, .exact)
    }

    func testCleanupEntryClearsPreviousFiltersButPreservesSelectedFiles() {
        let store = EbbStore()
        store.findingsState.safety = "caution"
        store.findingsState.filter = "previous search"
        store.findingsState.showIgnored = true
        store.selectedFindings = ["keep-selection"]
        WorkspaceQuickAction.leftovers.perform(in: store)
        XCTAssertEqual(store.section, .findings)
        XCTAssertEqual(store.findingCategory, "leftover")
        XCTAssertEqual(store.findingsState.safety, "all")
        XCTAssertEqual(store.findingsState.filter, "")
        XCTAssertFalse(store.findingsState.showIgnored)
        XCTAssertEqual(store.selectedFindings, ["keep-selection"])
    }

    func testDeveloperScopeIncludesEveryDeveloperCategoryAndExcludesAppCaches() {
        for category in ["build-artifact", "package-cache", "sdk", "simulator", "stale-project"] {
            XCTAssertTrue(EbbCategory.matches(category, filter: "developer"))
        }
        XCTAssertFalse(EbbCategory.matches("app-cache", filter: "developer"))
        XCTAssertFalse(EbbCategory.matches("installer", filter: "leftover"))
    }
}
