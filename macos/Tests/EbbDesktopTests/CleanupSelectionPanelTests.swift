import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class CleanupSelectionPanelTests: XCTestCase {
    private func finding(_ id: String, action: String, safety: String = "regenerable") -> FindingView {
        .init(id: id, ruleId: "cache", title: id, category: "app-cache", safety: safety,
              bytes: 100, alloc: 100, why: "Fixture", impact: "Review", actions: [.init(kind: action)])
    }

    func testSelectionImpactFollowsTheReviewedActionAndExcludesProtectedItems() {
        let (_, kept) = CleanupWorkspaceFixture.protectedFindings()
        let selected = [finding("permanent", action: "delete"), finding("tool", action: "command"),
                        finding("user", action: "delete", safety: "user-data"), kept]
        let impact = CleanupSelectionImpact(selected)
        XCTAssertEqual(impact.bytes, 300)
        XCTAssertEqual(impact.permanent, 1)
        XCTAssertEqual(impact.tools, 1)
        XCTAssertEqual(impact.trash, 1)
        XCTAssertEqual(impact.caption, "1 permanent · 1 by tool · 1 to Trash")
        XCTAssertTrue(impact.detail.contains("empty the Trash"))
        XCTAssertTrue(impact.detail.contains("can’t undo"))
        XCTAssertEqual(CleanupSelectionImpact([finding("unknown", action: "future"), selected[2]]).caption, "1 to Trash · 1 other")
        XCTAssertEqual(CleanupSelectionImpact([selected[2]]).caption, "1 to Trash")
    }

    func testSizeRingIgnoresProtectedAndUnmeasuredActionsAndPreservesRelativeArea() {
        XCTAssertTrue(CleanupSizeSlice.distribution([(.permanent, 0), (.kept, 400)]).isEmpty)
        let slices = CleanupSizeSlice.distribution([(.permanent, 100), (.tool, 0), (.kept, 200), (.trash, 300)])
        XCTAssertEqual(slices.map(\.kind), [.permanent, .trash])
        XCTAssertEqual(slices.map(\.start), [0, 0.25])
        XCTAssertEqual(slices.map(\.end), [0.25, 1])
        XCTAssertEqual(CleanupSizeSlice.distribution([(.tool, .max), (.trash, .max)]).map(\.end), [0.5, 1])
    }

    func testPresetsCountOnlyNewReviewableItemsAndTheirRecordedActions() {
        let (mixed, kept) = CleanupWorkspaceFixture.protectedFindings()
        let permanent = finding("permanent", action: "delete")
        let tool = finding("tool", action: "command")
        let other = finding("other", action: "future")
        let personal = finding("personal", action: "delete", safety: "user-data")
        let all = CleanupWorkspaceFixture.findings() + [mixed, kept, permanent, tool, other, personal]
        let shown = [mixed, kept, permanent, permanent, personal]
        let checked: Set<String> = [mixed.id, "installers"]
        let choices = CleanupSelectionChoices(shown: shown, findings: all, checked: checked, isFindingLocations: false)
        XCTAssertEqual(choices.checkedCount, 2)
        XCTAssertEqual(choices.checkedOutside, ["installers"])
        XCTAssertEqual(choices[.shown].additions, [permanent.id, personal.id])
        XCTAssertEqual(choices[.shown].permanent, 1)
        XCTAssertEqual(choices[.appGenerated].additions, ["cache-previews", permanent.id, tool.id, other.id])
        XCTAssertEqual(choices[.appGenerated].outside, 3)
        XCTAssertEqual(choices[.appGenerated].permanent, 1)
        XCTAssertEqual(choices[.appGenerated].tools, 1)
        XCTAssertEqual(choices[.appGenerated].other, 1)

        let searching = CleanupSelectionChoices(shown: [], findings: all, checked: checked, isFindingLocations: true)
        XCTAssertNil(searching.checkedOutside)
        XCTAssertNil(searching[.shown].additions)
        XCTAssertEqual(searching[.appGenerated].additions, choices[.appGenerated].additions)
        XCTAssertEqual(searching[.appGenerated].outside, 0)
    }

    func testPanelShowsBothScopesAndTheirEffectsInBothAppearances() throws {
        let shown = [finding("permanent", action: "delete"), finding("checked", action: "trash")]
        let all = shown + [finding("tool", action: "command"), finding("trash", action: "trash")]
        let choices = CleanupSelectionChoices(shown: shown, findings: all, checked: ["earlier", "checked"], isFindingLocations: false)
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let host = NSHostingView(rootView: CleanupSelectionPanel(
                choices: choices, availability: .available, showsIgnored: .constant(false), input: .init(), matchesPaths: true,
                choose: { _ in XCTFail("Drawing must not check items") }))
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: host.fittingSize), styleMask: [.borderless],
                                  backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: appearance)
            window.contentView = host
            defer { window.contentView = nil }
            host.layoutSubtreeIfNeeded()
            let labels = ["Check items for review", "Items shown", "All app-generated items", "2 outside current filters",
                          "cleanup tool", "permanent deletion", "Show ignored", "Uncheck 1 outside this view", "all reviewable locations", "Clear 2 checked"]
            let frames = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
            for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label)), label) }
            let shownTitle = try XCTUnwrap(frames["Items shown"])
            let globalTitle = try XCTUnwrap(frames["All app-generated items"])
            let count = try XCTUnwrap(frames["2 outside current filters"])
            let footer = try XCTUnwrap(frames["Clear 2 checked"])
            XCTAssertGreaterThan(abs(shownTitle.midY - globalTitle.midY), 50)
            XCTAssertGreaterThan(abs(count.midY - footer.midY), 24)
            if let directory = ProcessInfo.processInfo.environment["EBB_CLEANUP_SELECTION_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                    .write(to: URL(fileURLWithPath: directory).appendingPathComponent("panel-\(appearance.rawValue).png"))
            }
        }
    }
}

extension CleanupSelectionPanelTests {
    func testProjectBreakdownPreservesDistinctSpellingsAndCountsEachFolderOnce() {
        func project(_ path: String, _ bytes: UInt64) -> FindingView {
            .init(id: path, ruleId: "stale", title: path, category: "stale-project", safety: "regenerable",
                  bytes: bytes, alloc: bytes, targets: [.init(path: path, bytes: bytes, alloc: bytes)],
                  why: "Build output", impact: "Rebuild")
        }
        let results = CleanupProject.grouped([
            project("/Projects/Café/.build", 100), project("/Projects/Café/.build", 100),
            project("/Projects/Café/node_modules", 200), project("/Projects/Cafe\u{301}/.build", 40),
            project("relative/build", 30), finding("other", action: "trash")
        ])
        XCTAssertEqual(results.map(\.bytes), [300, 40])
        XCTAssertEqual(results.first?.artifacts, [".build", "node_modules"])
        XCTAssertNotEqual(results.first?.id, results.last?.id)
    }
}
