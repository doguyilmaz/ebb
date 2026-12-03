import AppKit
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateCopyReviewTests: XCTestCase {
    func testDraftActionsRequireTheRecordedPathSpellingForSmallAndIndexedMatches() {
        let recorded = "/scan/Café.mov"
        let otherSpelling = "/scan/Cafe\u{301}.mov"
        for count in [2, 96] {
            let copies = (1..<count).map { DuplicateCopy(path: "/scan/Copy-\($0).mov", bytes: 1) }
            let group = DuplicateGroup(size: 10, copies: copies + [.init(path: recorded, bytes: 1)])
            let choices = DuplicateChoices()
            choices.compare(otherSpelling, in: group)
            XCTAssertTrue(choices.compared.isEmpty)
            choices.includeCopy(false, path: otherSpelling, in: group, revision: choices.resultRevision)
            XCTAssertTrue(choices.leftCopies.isEmpty)
            choices.keep(otherSpelling, in: group)
            XCTAssertTrue(choices.kept.isEmpty)
            choices.includeCopy(false, path: recorded, in: group, revision: choices.resultRevision)
            XCTAssertEqual(choices.leftCopies[group.id], [recorded])
            choices.keep(recorded, in: group)
            XCTAssertTrue(FilePathKey.matches(choices.kept[group.id], recorded))
            let request = DuplicateResult(root: "/scan", time: "fixture", groups: [group])
                .removalSelection(keeping: choices.kept, leaving: choices.leftCopies)
            XCTAssertTrue(FilePathKey.matches(request.copyGroups?.first?.keepPath ?? request.keepPaths.first, recorded))
        }
    }

    func testWideMatchDecisionBenchmark() throws {
        guard ProcessInfo.processInfo.environment["EBB_DUPLICATE_DECISION_BENCH"] == "1" else {
            throw XCTSkip("Enable the wide-match decision benchmark explicitly.")
        }
        let copies = (0..<16_384).map { DuplicateCopy(path: "/scan/Project-\($0)/Preview.mov", bytes: UInt64($0 + 1)) }
        let group = DuplicateGroup(size: 20_000, copies: copies)
        let choices = DuplicateChoices()
        let expectedTotal = copies.reduce(UInt64.zero) { $0 + $1.bytes }
        _ = choices.comparisonSavings(in: group)
        let left = copies[copies.count - 3]
        let start = ProcessInfo.processInfo.systemUptime
        let cpu = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
        var checksum: UInt64 = 0
        for iteration in 0..<96 {
            let keeper = copies[copies.count - 1 - iteration % 2]
            choices.keep(keeper.path, in: group)
            choices.includeCopy(false, path: left.path, in: group, revision: choices.resultRevision)
            let withoutLeft = choices.comparisonSavings(in: group)
            choices.includeCopy(true, path: left.path, in: group, revision: choices.resultRevision)
            let withLeft = choices.comparisonSavings(in: group)
            XCTAssertEqual(withoutLeft, expectedTotal - keeper.bytes - left.bytes)
            XCTAssertEqual(withLeft, expectedTotal - keeper.bytes)
            checksum += withLeft + withoutLeft
        }
        let cpuMS = Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - cpu) / 1_000_000
        print("DUPLICATE_DECISIONS copies=\(copies.count) cycles=96 wallMS=\((ProcessInfo.processInfo.systemUptime-start)*1000) cpuMS=\(cpuMS) checksum=\(checksum)")
    }

    func testEditingOneMatchInALargeResultKeepsExactTotalsAndMembership() throws {
        let count = 16_000
        let matches = (0..<count).map { index in
            DuplicateGroup(size: 100, copies: [
                .init(path: "/a/\(index)", bytes: 100),
                .init(path: "/b/\(index)", bytes: 30),
                .init(path: "/c/\(index)", bytes: 20)
            ])
        }
        let projection = DuplicateResultProjectionCache().project(
            .init(root: "/", time: "saved", groups: matches), filter: nil, keeping: [:])
        let start = ProcessInfo.processInfo.systemUptime
        for index in stride(from: 0, to: count, by: 200) {
            let group = matches[index]
            let scope = DuplicateReviewScope(projection, skipping: [matches[index + 1].id],
                keeping: [:], leaving: [group.id: [group.copies[1].path]])
            XCTAssertEqual(scope.extraCopyCount, count * 2 - 3)
            XCTAssertEqual(scope.extraBytes, UInt64(count * 50 - 80))
            XCTAssertEqual(scope.skippedCount, 1)
            XCTAssertEqual(scope.leftCopyCount, 1)
        }
        print("Sparse review, 80 scope updates (ms):", (ProcessInfo.processInfo.systemUptime - start) * 1000)
        let scope = DuplicateReviewScope(projection, skipping: [matches[2].id], keeping: [:],
            leaving: [matches[1].id: Set(matches[1].copies.dropFirst().map(\.path))])
        XCTAssertEqual(scope.includedGroupIDs(), Set([matches[0].id] + matches.dropFirst(3).map(\.id)))
    }

    func testRepeatedIDsAndHiddenEditsKeepVisibleScopeExact() {
        let first = DuplicateGroup(size: 10, copies: [.init(path: "/same"), .init(path: "/b", bytes: 10)])
        let second = DuplicateGroup(size: 20, copies: [.init(path: "/same"), .init(path: "/c", bytes: 20)])
        let other = DuplicateGroup(size: 40, copies: [.init(path: "/other"), .init(path: "/d", bytes: 40)])
        let projection = DuplicateResultProjectionCache().project(
            .init(root: "/", time: "older", groups: [first, second, other]), filter: nil, keeping: [:])
        let scope = DuplicateReviewScope(projection, skipping: ["/missing", first.id], keeping: [:],
                                        leaving: [first.id: ["/b"], "/hidden": ["/hidden/copy"]])
        XCTAssertEqual(scope.includedCount, 1)
        XCTAssertEqual(scope.includedGroupIDs(), [other.id])
        XCTAssertEqual(scope.extraBytes, 40)
        XCTAssertEqual(scope.extraCopyCount, 1)
        XCTAssertEqual(scope.skippedCount, 2)
        XCTAssertEqual(scope.leftCopyCount, 0)
    }

    func testUncheckingAnExtraChangesTheFooterAndWireScopeWithoutMovingTheKeeper() throws {
        let choices = DuplicateChoices()
        let group = DuplicateGroup(size: 100, copies: [
            .init(path: "/scan/Primary/Studio.png", bytes: 40),
            .init(path: "/scan/Archive/Studio.png", bytes: 30),
            .init(path: "/scan/Inbox/Studio.png", bytes: 20),
        ])
        let result = DuplicateResult(root: "/scan", time: "2026-11-26T12:00:00Z", groups: [group])
        let projection = DuplicateResultProjectionCache().display(.init(result: result, filter: nil), keeping: [:]).projection
        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        coordinator.showsGroups = false
        coordinator.supportsCopyReview = true
        coordinator.canChangeCopyReview = true
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 585, height: 240),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = scroll
        defer { window.contentView = nil }
        coordinator.update([group], root: result.root)
        window.layoutIfNeeded()
        scroll.layoutSubtreeIfNeeded()
        let table = try XCTUnwrap(coordinator.table)
        let keeper = try XCTUnwrap(table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? DuplicateCopyRowCell)
        let archive = try XCTUnwrap(table.view(atColumn: 0, row: 1, makeIfNecessary: true) as? DuplicateCopyRowCell)
        let action = archive.reviewCell.button
        XCTAssertFalse(keeper.reviewCell.button.isEnabled)
        XCTAssertEqual(action.state, .on)
        XCTAssertTrue(archive.bounds.contains(archive.reviewCell.frame))
        XCTAssertTrue(archive.reviewCell.bounds.contains(action.frame))
        let before = archive.frame
        action.performClick(nil)
        XCTAssertEqual(action.state, .off)
        XCTAssertEqual(archive.frame, before)
        XCTAssertTrue(archive.metadataCell.size.isHidden)
        XCTAssertEqual(group.copyToKeep(preferred: choices.kept[group.id])?.path, group.copies[0].path)
        let scope = DuplicateReviewScope(projection, skipping: choices.skippedGroups, keeping: choices.kept, leaving: choices.leftCopies)
        XCTAssertEqual(scope.extraCopyCount, 1)
        XCTAssertEqual(scope.extraBytes, 20)
        XCTAssertEqual(scope.leftCopyCount, 1)
        let request = result.removalSelection(leaving: choices.leftCopies)
        XCTAssertEqual(request.copyGroups, [.init(keepPath: group.copies[0].path, targetPaths: [group.copies[2].path])])
        struct OlderSelection: Decodable { let keepPaths: [String] }
        let old = try JSONDecoder().decode(OlderSelection.self, from: JSONEncoder().encode(request))
        XCTAssertTrue(old.keepPaths.isEmpty)
        let revision = choices.resultRevision
        choices.resetResultChoices(for: result)
        choices.includeCopy(false, path: group.copies[2].path, in: group, revision: revision)
        XCTAssertTrue(choices.leftCopies.isEmpty)
    }
}
