import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class PreferencesDraftTests: XCTestCase {
    func testReviewShowsOverlappingEditsAndNewlySavedProtection() throws {
        let state = PreferencesState()
        let previous = Settings(root: "/owned/Original", threads: 0, staleDays: 30, largeFile: "1GiB", protect: ["~/Documents/**"], backgroundScans: true, lowSpaceGb: 10)
        let latest = Settings(root: "/owned/External", threads: 5, staleDays: 30, largeFile: "1GiB",
                              protect: ["~/Documents/**", "~/Pictures/**"], backgroundScans: true, lowSpaceGb: 10)
        state.accept(previous)
        state.root = "/owned/Draft"
        state.removeProtection("~/Documents/**")
        state.accept(latest)

        let rows = PreferenceReviewRow.compare(previous: previous, current: latest, draft: try XCTUnwrap(state.draft))
        let location = try XCTUnwrap(rows.first { $0.id == "root" })
        XCTAssertEqual(location.previous, "/owned/Original")
        XCTAssertEqual(location.current, "/owned/External")
        XCTAssertEqual(location.edit, "/owned/Draft")
        let added = try XCTUnwrap(rows.first { $0.title == "~/Pictures/**" })
        XCTAssertEqual(added.previous, "Rule absent")
        XCTAssertEqual(added.current, "Add protection rule")
        XCTAssertNil(added.edit)
        let removed = try XCTUnwrap(rows.first { $0.title == "~/Documents/**" })
        XCTAssertEqual(removed.current, "Protected by this rule")
        XCTAssertEqual(removed.edit, "Rule removed")

        state.updateDraftFromSaved()
        XCTAssertEqual(state.baseline, latest)
        XCTAssertEqual(state.draft?.root, "/owned/Draft")
        XCTAssertEqual(state.draft?.threads, 5)
        XCTAssertEqual(state.protectionPatterns, ["~/Pictures/**"])
    }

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

    func testProtectionRowsShowEffectiveChangesBeforeSavedRules() {
        let state = PreferencesState()
        let saved = ["~/Documents/**", "~/Projects/**", "~/Projects/**", "~/Pictures/**"]
        state.accept(Settings(root: "", threads: 0, staleDays: 90, largeFile: "1GB", protect: saved, backgroundScans: true, lowSpaceGb: 20))
        state.removeProtection("~/Documents/**")
        state.removeProtection("~/Projects/**")
        state.addProtection("~/Music/**")
        state.addProtection("~/Downloads/**")

        let rows = ProtectionDraftRow.rows(saved: saved, draft: state.protectionPatterns)
        XCTAssertEqual(rows.map(\.pattern), ["~/Downloads/**", "~/Music/**", "~/Documents/**", "~/Projects/**", "~/Pictures/**"])
        XCTAssertEqual(rows.map(\.state), [.pendingAddition, .pendingAddition, .pendingRemoval, .saved, .saved])
        XCTAssertEqual(state.draft?.protect, ["~/Projects/**", "~/Pictures/**", "~/Music/**", "~/Downloads/**"])
        XCTAssertEqual(state.baseline?.protect, saved)

        state.discardChanges()
        let restored = ProtectionDraftRow.rows(saved: saved, draft: state.protectionPatterns)
        XCTAssertEqual(restored.map(\.pattern), saved)
        XCTAssertTrue(restored.allSatisfy { $0.state == .saved })
        XCTAssertEqual(Set(restored.map(\.id)).count, saved.count)
    }

    func testFolderPickerRulesRoundTripNamesAsLiteralPaths() throws {
        let folder = #"/owned/Studio [A]/{B}/Exports*?/S\T "#
        let pattern = try ProtectionRule.folderPattern(path: folder, supportsEscaping: true)
        XCTAssertEqual(pattern, #"/owned/Studio \[A\]/\{B\}/Exports\*\?/S\\T /**"#)
        let rule = ProtectionRule(pattern: pattern)
        XCTAssertEqual(rule.folderPath, folder)
        XCTAssertEqual(rule.title, #"S\T "#)
        XCTAssertTrue(rule.requiresEscapedProtectionSupport)
        XCTAssertEqual(try ProtectionRule.folderPattern(path: "/", supportsEscaping: false), "/**")
        XCTAssertEqual(try ProtectionRule.folderPattern(path: "/owned/Ordinary", supportsEscaping: false), "/owned/Ordinary/**")
        XCTAssertThrowsError(try ProtectionRule.folderPattern(path: folder, supportsEscaping: false))
        XCTAssertThrowsError(try ProtectionRule.folderPattern(path: "/owned/Line\nBreak", supportsEscaping: true))
        XCTAssertNil(ProtectionRule(pattern: "/owned/{One,Two}/**").folderPath)
    }

    func testFolderPickerKeepsTheResolvedLocationForASelectedAlias() throws {
        let files = FileManager.default
        let fixture = files.temporaryDirectory.appendingPathComponent("ebb-protection-\(UUID())", isDirectory: true)
        let target = fixture.appendingPathComponent("Studio [A]", isDirectory: true)
        let alias = fixture.appendingPathComponent("Same folder", isDirectory: true)
        try files.createDirectory(at: target, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: fixture) }
        try files.createSymbolicLink(at: alias, withDestinationURL: target)
        let direct = try ProtectionRule.folderPattern(url: target, supportsEscaping: true)
        let selected = try ProtectionRule.folderPattern(url: alias, supportsEscaping: true)
        XCTAssertEqual(selected, direct)
        XCTAssertTrue(try XCTUnwrap(ProtectionRule(pattern: selected).folderPath).hasSuffix("/Studio [A]"))
        XCTAssertThrowsError(try ProtectionRule.folderPattern(url: fixture.appendingPathComponent("Missing"), supportsEscaping: true))
    }
}
