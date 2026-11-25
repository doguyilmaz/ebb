import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class PreferencesDraftTests: XCTestCase {
    func testFractionalReminderFromSavedPreferencesIsPreservedUntilEdited() {
        let state = PreferencesState()
        state.accept(Settings(root: "", threads: 0, staleDays: 30, largeFile: "1GiB", backgroundScans: true, lowSpaceGb: 12.5))
        XCTAssertEqual(state.lowSpace, "12.5")
        XCTAssertFalse(state.dirty)
        XCTAssertNil(state.lowSpaceIssue)
        state.root = "/owned/Edited"
        XCTAssertEqual(state.draft?.lowSpaceGb, 12.5)
        state.lowSpace = "12.7"
        XCTAssertNil(state.draft)
        XCTAssertNotNil(state.lowSpaceIssue)
    }

    func testDiscardRestoresEveryEnginePreferenceWithoutWritingOrLiftingProtections() {
        let state = PreferencesState()
        let baseline = Settings(root: "/owned/Original", threads: 4, staleDays: 30, largeFile: "2GB", protect: ["~/Documents/**"], backgroundScans: false, lowSpaceGb: 10)
        state.accept(baseline)
        state.root = "/owned/Draft"; state.threads = 12; state.staleDays = "180"; state.largeFile = "4GB"
        state.protect = ""; state.background = true; state.lowSpace = "40"
        XCTAssertTrue(state.dirty)
        state.saveError = "Fixture error"; state.discardChanges()
        XCTAssertEqual(state.draft, baseline); XCTAssertFalse(state.dirty); XCTAssertNil(state.saveError)
    }

    func testProtectionSuggestionsDoNotDuplicateExistingPatternsOrDiscardEdits() {
        let state = PreferencesState()
        state.accept(Settings(root: "", threads: 0, staleDays: 90, largeFile: "1GB", protect: ["~/Documents/**"], backgroundScans: true, lowSpaceGb: 20))
        state.protect += "\n~/Projects/**"
        state.addProtection("~/Documents/**"); state.addProtection("~/Pictures/**")
        XCTAssertEqual(state.protectionPatterns, ["~/Documents/**", "~/Projects/**", "~/Pictures/**"])
        state.saving = true; state.discardChanges()
        XCTAssertEqual(state.protectionPatterns, ["~/Documents/**", "~/Projects/**", "~/Pictures/**"])
    }

    func testRemovingOneVisibleRuleKeepsOtherRulesAndCustomPatterns() {
        let state = PreferencesState()
        let baseline = Settings(root: "", threads: 0, staleDays: 90, largeFile: "1GB", protect: ["~/Documents/**", "**/client-*/**", "~/Pictures/**"], backgroundScans: true, lowSpaceGb: 20)
        state.accept(baseline)
        state.removeProtection("/no-longer-listed/**")
        XCTAssertEqual(state.draft, baseline)
        state.removeProtection("~/Documents/**")
        XCTAssertEqual(state.protectionPatterns, ["**/client-*/**", "~/Pictures/**"])
        XCTAssertTrue(state.dirty)
        state.discardChanges(); XCTAssertEqual(state.draft, baseline)
        XCTAssertEqual(ProtectionRule(pattern: "~/Documents/**").title, "Documents")
        XCTAssertEqual(ProtectionRule(pattern: "**/client-*/**").title, "Custom pattern")
        XCTAssertEqual(ProtectionRule(pattern: "/**").title, "This Mac")
    }
}
