import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicatePathInspectionTests: XCTestCase {
    func testRecordedSpellingsStayDistinctAndRoundTripIncludingLiteralPercent() {
        let paths = ["/disk/100%/Caf\u{e9}.pdf", "/disk/100%/Cafe\u{301}.pdf"]
        XCTAssertEqual(paths[0], paths[1])
        let spellings = paths.map { FilePathKey(path: $0).encodedSpelling }
        XCTAssertEqual(spellings, ["/disk/100%25/Caf%C3%A9.pdf", "/disk/100%25/Cafe%CC%81.pdf"])
        for (original, encoded) in zip(paths, spellings) {
            XCTAssertEqual(encoded.removingPercentEncoding.map { Data($0.utf8) }, Data(original.utf8))
        }
    }

    func testBatchReviewExplainsTheLocationConflictAndRecoversAfterSkippingIt() throws {
        let a = DuplicateCopy(path: "/scan/Caf\u{e9}.pdf", bytes: 4096)
        let b = DuplicateCopy(path: "/scan/Cafe\u{301}.pdf", bytes: 4096)
        let group = DuplicateGroup(size: 4096, copies: [a, b, .init(path: "/scan/spare.pdf", bytes: 4096)])
        let independent = DuplicateGroup(size: 8192, copies: [.init(path: "/scan/one", bytes: 8192), .init(path: "/scan/two", bytes: 8192)])
        let result = DuplicateResult(root: "/scan", time: "fixture", groups: [group, independent], verification: "stable-files-v1")
        let restored = try JSONDecoder().decode(DuplicateResult.self, from: JSONEncoder().encode(result))
        XCTAssertEqual(restored.groups.map(\.hasIndistinguishablePaths), [true, false])
        let store = try OverviewFixture.store()
        store.section = .duplicates
        store.duplicates = .init(result: restored)
        store.duplicateChoices.focus(independent)
        let view = DuplicatesView(store: store).buttonStyle(EbbButtonStyle()).background(EbbTheme.paper)
        let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 1112, height: 704))
        defer { window.contentView = nil }
        let footer = CGRect(x: 0, y: host.isFlipped ? 642 : 0, width: 1112, height: 62)
        let labels = ["Check file locations", "Remove extras in 1 included match"]
        let initial = try RenderedViewText.frames(in: host, labels: labels, region: footer)
        XCTAssertNotNil(initial[labels[0]])
        XCTAssertNil(initial[labels[1]])
        let choices = store.duplicateChoices
        choices.include(false, group: group, revision: choices.resultRevision)
        host.layoutSubtreeIfNeeded()
        let updated = try RenderedViewText.frames(in: host, labels: labels, region: footer)
        XCTAssertNil(updated[labels[0]])
        XCTAssertNotNil(updated[labels[1]])
    }

    func testGroupRowsRevealEachRecordedSpellingAndKeepDraftControlsInactive() throws {
        let paths = ["/scan/Caf\u{e9}.pdf", "/scan/Cafe\u{301}.pdf"]
        let group = DuplicateGroup(size: 4096, copies: paths.map { .init(path: $0, bytes: 4096) })
        let choices = DuplicateChoices()
        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        coordinator.showsGroups = true
        coordinator.canChangeKeeper = true
        coordinator.supportsCopyReview = true
        coordinator.canChangeCopyReview = true
        var revealed: [Data] = []
        coordinator.reveal = { revealed.append(Data($0.utf8)) }
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 700, height: 300),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = scroll
        defer { window.contentView = nil }
        coordinator.update([group], root: "/scan")
        window.layoutIfNeeded()
        scroll.layoutSubtreeIfNeeded()
        let table = try XCTUnwrap(coordinator.table)
        for index in paths.indices {
            let row = index + 1
            let cell = try XCTUnwrap(table.view(atColumn: 0, row: row, makeIfNecessary: false) as? DuplicateCopyRowCell)
            XCTAssertFalse(cell.keepCell.button.isEnabled)
            XCTAssertFalse(cell.reviewCell.button.isEnabled)
            let menu = try XCTUnwrap(coordinator.menu(row: row))
            XCTAssertFalse(try XCTUnwrap(menu.item(withTitle: "Keep this copy")).isEnabled)
            cell.finderCell.button.performClick(nil)
        }
        XCTAssertEqual(revealed, paths.map { Data($0.utf8) })
    }

    func testMatchingPathsRemainInspectableAndIndependentMatchCanBeReviewed() throws {
        let first = "/SampleDisk/Artwork/Caf\u{e9}.pdf"
        let next = "/SampleDisk/Artwork/Cafe\u{301}.pdf"
        let ambiguous = DuplicateGroup(size: 4096, copies: [DuplicateCopy(path: first), DuplicateCopy(path: next)])
        let other = DuplicateGroup(size: 8192, copies: [.init(path: "/SampleDisk/Work/notes"), .init(path: "/SampleDisk/Backup/notes")])
        let result = DuplicateResult(root: "/SampleDisk", time: "fixture", groups: [ambiguous, other])
        XCTAssertTrue(ambiguous.hasIndistinguishablePaths)
        XCTAssertFalse(other.hasIndistinguishablePaths)
        let choices = DuplicateChoices()
        choices.focus(ambiguous)
        for expanded in [false, true] {
            choices.comparisonExpanded = expanded
            let view = DuplicateComparisonWorkspace(result: result, matches: result.groups, choices: choices,
                reveal: { _ in }, canReview: true, supportsCopyReview: true)
                .buttonStyle(EbbButtonStyle()).background(EbbTheme.paper)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 1000, height: 520))
            defer { window.contentView = nil }
            let labels = ["Check file locations", "Inspect path spelling", "Leave this match out of review",
                          "Show in Finder", "No matches in this view", "Remove 1 extra copy"]
            let seen = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
            for label in labels.prefix(4) { XCTAssertNotNil(seen[label], label) }
            for label in labels.suffix(2) { XCTAssertNil(seen[label], label) }
            if let directory = ProcessInfo.processInfo.environment["EBB_DUPLICATE_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to:
                    URL(fileURLWithPath: directory).appendingPathComponent(expanded ? "locations-expanded.png" : "locations.png"))
            }
        }
        choices.keep(next, in: ambiguous)
        choices.includeCopy(false, path: next, in: ambiguous, revision: choices.resultRevision)
        XCTAssertTrue(choices.kept.isEmpty && choices.leftCopies.isEmpty)
        choices.include(false, group: ambiguous, revision: choices.resultRevision)
        let projection = choices.resultProjection.project(result, filter: nil, keeping: [:])
        let scope = DuplicateReviewScope(projection, skipping: choices.skippedGroups, keeping: [:])
        XCTAssertEqual(scope.includedGroupIDs(), [other.id])
        let selection = result.removalSelection(including: scope.includedGroupIDs())
        XCTAssertEqual(selection.keepPaths, [other.copies[0].path])
        XCTAssertNotNil(DuplicateReviewExpectation(result: result, selection: selection, groups: scope.includedGroupIDs()))
    }
}
