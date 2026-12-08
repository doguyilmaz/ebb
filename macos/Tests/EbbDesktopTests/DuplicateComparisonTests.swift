import AppKit
import EbbCore
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateComparisonTests: XCTestCase {
    override class func setUp() {
        super.setUp()
        UserDefaults.standard.register(defaults: ["duplicates.comparison": true])
    }

    private func group(_ index: Int, count: Int = 3, stamped: Bool = false) -> DuplicateGroup {
        .init(size: 4_000_000, copies: (0..<count).map { copy in
            let stamp = stamped ? DuplicateFileStamp(dev: 1, ino: UInt64(1 + index * count + copy), size: 4_000_000,
                modified: 1_700_000_000, changed: 1, mode: 420, links: 1) : nil
            return .init(path: "/SampleDisk/Creative projects/Archive \(index)-\(copy)/Travel photograph — İstanbul 東京.png",
                mtime: 1_700_000_000, bytes: 4_000_000, stamp: stamp)
        })
    }
    func testCopySelectionOnlyChangesComparisonAndKeepsCollapsedGroupPreferences() throws {
        let choices = DuplicateChoices(), group = group(1)
        choices.collapsedGroups = ["unrelated-group"]
        let coordinator = DuplicateOutlineCoordinator(choices: choices); coordinator.showsGroups = false
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        coordinator.update([group])
        let table = try XCTUnwrap(coordinator.table)
        XCTAssertEqual(table.numberOfRows, 3)
        XCTAssertEqual(table.accessibilityLabel(), "Copies of the selected file")
        XCTAssertEqual(table.accessibilityHelp(), "Select a copy to compare it. Press Space to keep the selected copy instead.")
        table.selectRowIndexes([2], byExtendingSelection: false)
        XCTAssertEqual(choices.comparison(in: group)?.path, group.copies[2].path)
        XCTAssertTrue(choices.kept.isEmpty)
        XCTAssertEqual(choices.collapsedGroups, ["unrelated-group"])
        coordinator.keep(try XCTUnwrap(table.item(atRow: 2) as? DuplicateOutlineNode))
        XCTAssertEqual(choices.selectedGroupID, group.id, "Keeping a copy must pin the open match even if its space ranking changes")
        XCTAssertEqual(group.copyToKeep(preferred: choices.kept[group.id])?.path, group.copies[2].path)
        XCTAssertNotEqual(choices.comparison(in: group)?.path, group.copies[2].path)
        XCTAssertNotNil(scroll.documentView)
        coordinator.showsGroups = true; coordinator.update([group])
        XCTAssertEqual(table.accessibilityLabel(), "Duplicate groups and copies")
        XCTAssertTrue(table.accessibilityHelp()?.contains("Expand a group") == true)
    }

    func testGroupsSelectionHandsOffTheExactMatchAndCopyWithoutChangingKeepers() throws {
        let choices = DuplicateChoices(), first = group(1), second = group(2)
        choices.selectedGroupID = first.id
        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        var opened = 0
        coordinator.openComparison = { opened += 1; return true }
        coordinator.update([first, second])
        let table = try XCTUnwrap(scroll.documentView as? DuplicateOutlineView)
        let row = try XCTUnwrap((0..<table.numberOfRows).first { row in
            (table.item(atRow: row) as? DuplicateOutlineNode)?.rowIdentity == .copy(group: second.id, path: second.copies[2].path)
        })
        table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        XCTAssertEqual(choices.selectedGroupID, second.id)
        XCTAssertEqual(choices.comparison(in: second)?.path, second.copies[2].path)
        XCTAssertTrue(choices.kept.isEmpty)
        XCTAssertTrue(coordinator.compareCurrent())
        XCTAssertEqual(opened, 1)
        XCTAssertEqual(choices.comparison(in: second)?.path, second.copies[2].path)
        XCTAssertTrue(choices.kept.isEmpty)
        let comparison = DuplicateOutlineCoordinator(choices: choices)
        comparison.showsGroups = false
        let comparisonScroll = DuplicateFilesOutline.makeScrollView(coordinator: comparison)
        comparison.update([second])
        XCTAssertEqual((comparisonScroll.documentView as? DuplicateOutlineView)?.selectedRow, 2)
        coordinator.openComparison = { false }
        XCTAssertFalse(coordinator.compareCurrent())
        XCTAssertEqual(opened, 1)
    }

    func testGroupsHandoffSelectsTheImplicitFilteredMatchAndReturnOpensIt() throws {
        let choices = DuplicateChoices(), hidden = group(1), visible = group(2)
        choices.focus(hidden)
        let path = visible.copies[2].path
        let hit = DuplicateFilterHit(first: path, second: nil)
        let revision = choices.resultRevision
        choices.handoffToGroups([visible], filterHits: [visible.id: hit], revision: revision)

        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        let table = try XCTUnwrap(scroll.documentView as? DuplicateOutlineView)
        var opened = 0
        coordinator.openComparison = { opened += 1; return true }
        coordinator.update([visible], filterHits: [visible.id: hit])
        XCTAssertEqual(choices.selectedGroupID, visible.id)
        let selected = try XCTUnwrap(table.item(atRow: table.selectedRow) as? DuplicateOutlineNode)
        XCTAssertEqual(selected.rowIdentity, .copy(group: visible.id, path: path))
        XCTAssertTrue(choices.compared.isEmpty, "Following a filter does not turn it into a manual comparison choice")
        let press = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
        table.keyDown(with: press)
        XCTAssertEqual(opened, 1)
        XCTAssertEqual(choices.comparison(in: visible)?.path, visible.copies[2].path)
        XCTAssertTrue(choices.kept.isEmpty)

        choices.handoffToGroups([visible], revision: revision)
        choices.handoffToGroups([], revision: revision)
        XCTAssertEqual(choices.selectedGroupID, visible.id)
        XCTAssertNil(choices.takeGroupHandoff(), "A pending projection retires its earlier handoff")
        choices.resetResultChoices()
        choices.handoffToGroups([hidden], revision: revision)
        XCTAssertEqual(choices.selectedGroupID, visible.id)
        XCTAssertNil(choices.takeGroupHandoff(), "A replaced result cannot transfer a pending selection")
    }

    func testGroupsHandoffRevealsAnOffscreenMatchAndKeepsAVisibleReadingPosition() throws {
        let choices = DuplicateChoices()
        let matches = (0..<140).map { group($0) }
        let target = matches[80]
        let revision = choices.resultRevision
        choices.keep(target.copies[2].path, in: target)
        choices.compare(target.copies[1].path, in: target)
        choices.includeCopy(false, path: target.copies[1].path, in: target, revision: revision)
        choices.include(false, group: target, revision: revision)
        let collapsed: Set<String> = [target.id, matches[10].id]
        choices.collapsedGroups = collapsed
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 680, height: 280),
            styleMask: [.borderless], backing: .buffered, defer: false)
        defer { window.contentView = nil }
        for savedPosition in [0.0, 5_240.0] {
            let dark = savedPosition > 0
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let coordinator = DuplicateOutlineCoordinator(choices: choices)
            coordinator.startsCollapsed = true
            let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
            window.contentView = scroll
            choices.scrollPosition = savedPosition
            choices.handoffToGroups(matches, revision: revision)
            coordinator.update(matches)
            scroll.layoutSubtreeIfNeeded()

            let table = try XCTUnwrap(scroll.documentView as? DuplicateOutlineView)
            let row = table.selectedRow
            let node = try XCTUnwrap(table.item(atRow: row) as? DuplicateOutlineNode)
            XCTAssertEqual(node.rowIdentity, .copy(group: target.id, path: target.copies[1].path))
            XCTAssertTrue(table.visibleRect.contains(table.rect(ofRow: row)))
            XCTAssertEqual(table.numberOfRows, matches.count + target.copies.count, "Only the comparison's group opens")
            XCTAssertEqual(choices.collapsedGroups, collapsed)
            XCTAssertTrue(choices.expandedGroups.isEmpty)
            let cell = try XCTUnwrap(table.view(atColumn: 0, row: row, makeIfNecessary: true) as? DuplicateCopyRowCell)
            XCTAssertFalse(cell.comparisonMarker.isHidden)
            if savedPosition > 0 { XCTAssertEqual(scroll.contentView.bounds.minY, savedPosition, accuracy: 1) }
            XCTAssertEqual(choices.kept[target.id], target.copies[2].path)
            XCTAssertEqual(choices.comparison(in: target)?.path, target.copies[1].path)
            XCTAssertEqual(choices.skippedGroups, [target.id])
            XCTAssertEqual(choices.leftCopies[target.id], [target.copies[1].path])
            XCTAssertNil(choices.takeGroupHandoff())
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                scroll.drawsBackground = true
                scroll.backgroundColor = EbbTheme.nativePanel
                let bitmap = try XCTUnwrap(scroll.bitmapImageRepForCachingDisplay(in: scroll.bounds))
                scroll.cacheDisplay(in: scroll.bounds, to: bitmap)
                let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("duplicate-handoff-\(dark ? "dark" : "light").png"))
            }
        }
        let fresh = DuplicateOutlineCoordinator(choices: choices)
        fresh.startsCollapsed = true
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: fresh)
        window.contentView = scroll
        fresh.update(matches)
        XCTAssertEqual(fresh.table?.numberOfRows, matches.count, "A new outline still uses the saved disclosure choices")
    }

    func testOldKeepMenuCannotReapplyAChoiceAfterTheResultChangesAtTheSamePaths() throws {
        let choices = DuplicateChoices(), match = group(1)
        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        coordinator.update([match])
        let table = try XCTUnwrap(scroll.documentView as? DuplicateOutlineView)
        let oldCopy = try XCTUnwrap(table.item(atRow: 2) as? DuplicateOutlineNode)
        let oldMenu = try XCTUnwrap(coordinator.menu(row: 2))

        choices.resetResultChoices()
        oldMenu.performActionForItem(at: 0)
        XCTAssertTrue(choices.kept.isEmpty)
        coordinator.update([match])
        coordinator.keep(oldCopy)
        oldMenu.performActionForItem(at: 0)
        XCTAssertTrue(choices.kept.isEmpty)
        let currentMenu = try XCTUnwrap(coordinator.menu(row: 2))
        currentMenu.performActionForItem(at: 0)
        XCTAssertEqual(choices.kept[match.id], match.copies[1].path)
    }

    func testGroupsFilteringRestoresTheTopRowAndPreservesHiddenCollapseChoices() throws {
        let choices = DuplicateChoices()
        let matches = (0..<12).map { group($0) }
        choices.collapsedGroups = [matches[0].id]
        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 680, height: 280), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = scroll
        defer { window.contentView = nil }
        coordinator.update(matches)
        scroll.layoutSubtreeIfNeeded()
        let table = try XCTUnwrap(scroll.documentView as? DuplicateOutlineView)
        let identity = DuplicateOutlineNode.RowIdentity.group(matches[6].id)
        func y() throws -> CGFloat {
            let row = try XCTUnwrap((0..<table.numberOfRows).first { row in
                (table.item(atRow: row) as? DuplicateOutlineNode)?.rowIdentity == identity
            })
            return table.rect(ofRow: row).minY
        }
        let position = try y() + 8
        scroll.contentView.scroll(to: CGPoint(x: 0, y: position))
        scroll.reflectScrolledClipView(scroll.contentView)
        let offset = try table.visibleRect.minY - y()
        XCTAssertLessThan(abs(offset), 64)

        coordinator.update(Array(matches.dropFirst(2)))
        scroll.layoutSubtreeIfNeeded()
        XCTAssertEqual(try table.visibleRect.minY - y(), offset, accuracy: 1)
        XCTAssertEqual(choices.collapsedGroups, [matches[0].id])

        coordinator.update(matches)
        scroll.layoutSubtreeIfNeeded()
        let first = try XCTUnwrap(table.item(atRow: 0) as? DuplicateOutlineNode)
        XCTAssertFalse(table.isItemExpanded(first))
    }
    func testComparisonUsesAValidFallbackAfterTheSelectedCopyDisappears() {
        let choices = DuplicateChoices(), original = group(1)
        choices.compared[original.id] = original.copies[2].path
        let refreshed = DuplicateGroup(size: original.size, copies: Array(original.copies.prefix(2)))
        XCTAssertEqual(choices.comparison(in: refreshed)?.path, refreshed.copies[1].path)
    }

    func testLargeComparisonUsesExactOffsetsAndSavingsAcrossDraftAndResultChanges() throws {
        let match = group(2, count: 4096, stamped: true)
        let choices = DuplicateChoices()
        let middle = match.copies[2048].path
        let last = try XCTUnwrap(match.copies.last?.path)
        let excluded = match.copies[4000].path
        let revision = choices.resultRevision

        choices.keep(middle, in: match)
        choices.focus(match, copy: last)
        let initial = match.extraBytes(keeping: middle)
        XCTAssertEqual(choices.comparisonSavings(in: match), initial)
        XCTAssertEqual(choices.copyOffset(of: last, in: match), 4095)
        choices.stepComparison(in: match, forward: false, revision: revision)
        XCTAssertEqual(choices.comparisonPair(in: match)?.compared, match.copies[4094])
        XCTAssertEqual(choices.comparisonSavings(in: match), initial)
        choices.includeCopy(false, path: excluded, in: match, revision: revision)
        XCTAssertEqual(choices.comparisonSavings(in: match), initial - match.copies[4000].bytes)

        var reordered = match.copies
        reordered.swapAt(1, 4094)
        reordered[2] = .init(path: reordered[2].path, bytes: 0)
        let replacement = DuplicateGroup(size: match.size, copies: reordered)
        XCTAssertEqual(replacement.id, match.id)
        XCTAssertEqual(choices.comparisonPair(in: replacement)?.position, 2)
        XCTAssertEqual(choices.copyOffset(of: reordered[1].path, in: replacement), 1)
        XCTAssertEqual(choices.comparisonSavings(in: replacement),
                       replacement.extraBytes(keeping: middle, leaving: [excluded]))

        choices.resetResultChoices(for: .init(root: "/SampleDisk", time: "new", groups: [replacement]))
        XCTAssertEqual(choices.comparisonPair(in: replacement)?.kept, reordered[0])
        XCTAssertEqual(choices.comparisonPair(in: replacement)?.compared, reordered[1])
        XCTAssertEqual(choices.comparisonSavings(in: replacement), replacement.extraBytes())
    }

    func testLocatingAComparedCopySwitchesScopeAndRevealsTheExactOffscreenCopy() throws {
        let choices = DuplicateChoices(), match = group(1, count: 1024)
        let compared = match.copies[880].path
        let revision = choices.resultRevision
        choices.focus(match, copy: compared)
        choices.includeCopy(false, path: compared, in: match, revision: revision)
        choices.comparisonCopyScope = .inReview
        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        coordinator.showsGroups = false
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        let table = try XCTUnwrap(coordinator.table)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 620, height: 280),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = scroll
        defer { window.contentView = nil }
        let filter = DuplicateCopyListFilter(scope: .inReview, keeper: match.copies[0].path,
                                             leftInPlace: [compared], matchSkipped: false)
        coordinator.update([match], comparisonCardPath: compared, copyListFilter: filter)
        scroll.layoutSubtreeIfNeeded()
        XCTAssertEqual(table.numberOfRows, 1022)
        XCTAssertEqual(table.selectedRow, -1)

        choices.locateComparisonInAllCopies(in: match, revision: revision, filterHit: nil)
        coordinator.update([match], comparisonCardPath: compared)
        scroll.layoutSubtreeIfNeeded()
        XCTAssertEqual(choices.comparisonCopyScope, .all)
        XCTAssertEqual(table.selectedRow, 880)
        XCTAssertTrue(table.visibleRect.contains(table.rect(ofRow: 880)))
        XCTAssertEqual((table.item(atRow: 880) as? DuplicateOutlineNode)?.rowIdentity,
                       .copy(group: match.id, path: compared))
        XCTAssertEqual(choices.leftCopies[match.id], [compared])
        XCTAssertTrue(choices.kept.isEmpty)

        choices.resetResultChoices()
        choices.comparisonCopyScope = .staying
        choices.locateComparisonInAllCopies(in: match, revision: revision, filterHit: nil)
        XCTAssertEqual(choices.comparisonCopyScope, .staying)
        XCTAssertNil(choices.takeComparisonReveal(for: match.id))
    }

    func testComparisonStepsOverTheKeeperWithoutChangingTheReviewAndRejectsAnOldResult() throws {
        let choices = DuplicateChoices(), match = group(1, count: 5)
        let originals = match.copies.map(\.path)
        choices.keep(originals[2], in: match)
        let revision = choices.resultRevision
        let extras = [originals[0], originals[1], originals[3], originals[4]]

        choices.stepComparison(in: match, forward: false, revision: revision)
        for (index, path) in extras.enumerated() {
            let pair = try XCTUnwrap(choices.comparisonPair(in: match))
            XCTAssertEqual(pair.kept.path, originals[2])
            XCTAssertEqual(pair.compared.path, path)
            XCTAssertEqual(pair.position, index + 1)
            XCTAssertEqual(pair.extraCount, extras.count)
            XCTAssertEqual(pair.previousPath, index == 0 ? nil : extras[index - 1])
            XCTAssertEqual(pair.nextPath, index + 1 == extras.count ? nil : extras[index + 1])
            choices.stepComparison(in: match, forward: true, revision: revision)
        }
        XCTAssertEqual(choices.comparison(in: match)?.path, originals[4], "The last copy must not wrap")
        choices.stepComparison(in: match, forward: false, revision: revision)
        choices.stepComparison(in: match, forward: false, revision: revision)
        XCTAssertEqual(choices.comparison(in: match)?.path, originals[1])
        XCTAssertEqual(match.extraPaths(keeping: choices.kept[match.id]), extras)

        choices.resetResultChoices(for: .init(root: "/SampleDisk", time: "new", groups: [match]))
        choices.stepComparison(in: match, forward: true, revision: revision)
        XCTAssertTrue(choices.compared.isEmpty)
        XCTAssertTrue(choices.kept.isEmpty)
    }

    func testComparisonArrowsRevealTheExactCopyWithoutChangingTheReviewOrMovingVisibleRows() throws {
        let choices = DuplicateChoices(), match = group(1, count: 120)
        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        coordinator.showsGroups = false
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        let table = try XCTUnwrap(coordinator.table)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 680, height: 280),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = scroll
        defer { window.contentView = nil }
        let revision = choices.resultRevision
        choices.keep(match.copies[0].path, in: match)
        choices.includeCopy(false, path: match.copies[3].path, in: match, revision: revision)
        coordinator.update([match])
        scroll.layoutSubtreeIfNeeded()
        table.selectRowIndexes([2], byExtendingSelection: false)
        let pastComparison = table.rect(ofRow: 65).minY
        scroll.contentView.scroll(to: NSPoint(x: 0, y: pastComparison))
        scroll.reflectScrolledClipView(scroll.contentView)
        XCTAssertFalse(table.visibleRect.intersects(table.rect(ofRow: 3)))

        choices.stepComparison(in: match, forward: true, revision: revision)
        coordinator.update([match])
        scroll.layoutSubtreeIfNeeded()
        XCTAssertEqual(choices.comparison(in: match)?.path, match.copies[3].path)
        XCTAssertEqual(table.selectedRow, 3)
        XCTAssertTrue(table.visibleRect.contains(table.rect(ofRow: 3)))
        let compared = try XCTUnwrap(table.view(atColumn: 0, row: 3, makeIfNecessary: true) as? DuplicateCopyRowCell)
        XCTAssertFalse(compared.comparisonMarker.isHidden)

        let nearComparison = table.rect(ofRow: 2).minY
        scroll.contentView.scroll(to: NSPoint(x: 0, y: nearComparison))
        scroll.reflectScrolledClipView(scroll.contentView)
        let origin = scroll.contentView.bounds.origin
        XCTAssertTrue(table.visibleRect.contains(table.rect(ofRow: 4)))
        choices.stepComparison(in: match, forward: true, revision: revision)
        coordinator.update([match])
        scroll.layoutSubtreeIfNeeded()
        XCTAssertEqual(table.selectedRow, 4)
        XCTAssertEqual(scroll.contentView.bounds.origin, origin)
        XCTAssertEqual(choices.kept[match.id], match.copies[0].path)
        XCTAssertEqual(choices.leftCopies[match.id], [match.copies[3].path])

        let hit = DuplicateFilterHit(first: match.copies[88].path, second: nil)
        choices.followFilter(in: match, revision: revision, filterHit: hit)
        coordinator.update([match], filterHits: [match.id: hit])
        scroll.layoutSubtreeIfNeeded()
        XCTAssertEqual(table.selectedRow, 88)
        XCTAssertTrue(table.visibleRect.contains(table.rect(ofRow: 88)))
        XCTAssertNil(choices.compared[match.id])
        XCTAssertEqual(choices.leftCopies[match.id], [match.copies[3].path])

        choices.requestComparisonReveal(in: match, revision: revision, filterHit: hit)
        choices.resetResultChoices(for: .init(root: "/SampleDisk", time: "new", groups: [match]))
        XCTAssertNil(choices.takeComparisonReveal(for: match.id))
    }

    func testMountedComparisonDeliversTheNewCardPathToItsNativeOutline() async throws {
        let match = group(1, count: 48)
        let choices = DuplicateChoices()
        choices.compare(match.copies[2].path, in: match)
        let result = DuplicateResult(root: "/SampleDisk", time: "2026-11-26T10:00:00Z", groups: [match])
        let (host, window) = AppLibraryFixture.mount(
            DuplicateComparisonWorkspace(result: result, matches: [match], choices: choices, reveal: { _ in }),
            size: CGSize(width: 1112, height: 700))
        defer { window.contentView = nil }
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
        let scroll = try XCTUnwrap(table.enclosingScrollView)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: table.rect(ofRow: 24).minY))
        scroll.reflectScrolledClipView(scroll.contentView)
        XCTAssertFalse(table.visibleRect.intersects(table.rect(ofRow: 3)))

        choices.stepComparison(in: match, forward: true, revision: choices.resultRevision)
        for _ in 0..<30 {
            host.layoutSubtreeIfNeeded()
            if table.selectedRow == 3, table.visibleRect.contains(table.rect(ofRow: 3)) { break }
            try await Task.sleep(for: .milliseconds(10))
        }

        XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === table })
        XCTAssertEqual(table.selectedRow, 3)
        XCTAssertTrue(table.visibleRect.contains(table.rect(ofRow: 3)))
        let cell = try XCTUnwrap(table.view(atColumn: 0, row: 3, makeIfNecessary: true) as? DuplicateCopyRowCell)
        XCTAssertFalse(cell.comparisonMarker.isHidden)
    }

    func testKeepingTheComparedThirdCopyLeavesThePreviousKeeperInView() throws {
        let choices = DuplicateChoices(), group = group(1)
        let coordinator = DuplicateOutlineCoordinator(choices: choices); coordinator.showsGroups = false
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        coordinator.update([group])
        let table = try XCTUnwrap(scroll.documentView as? DuplicateOutlineView)
        choices.keep(group.copies[1].path, in: group)
        table.selectRowIndexes([2], byExtendingSelection: false)
        XCTAssertEqual(choices.comparison(in: group)?.path, group.copies[2].path)
        table.selectRowIndexes([1], byExtendingSelection: false)
        XCTAssertEqual(choices.comparison(in: group)?.path, group.copies[2].path, "Focusing the kept row must not replace its companion.")
        table.selectRowIndexes([2], byExtendingSelection: false)
        coordinator.keepCurrent()
        XCTAssertEqual(choices.kept[group.id], group.copies[2].path)
        XCTAssertEqual(choices.comparison(in: group)?.path, group.copies[1].path)
        XCTAssertEqual(group.extraPaths(keeping: choices.kept[group.id]), [group.copies[0].path, group.copies[1].path])
    }

    func testExpandedPhotoCopiesRevealTheComparedRowAndKeepThePreviewViewport() throws {
        let match = group(1, count: 120, stamped: true)
        let result = DuplicateResult(root: "/SampleDisk", time: "2026-11-26T10:00:00Z", groups: [match])
        let choices = DuplicateChoices()
        choices.comparisonExpanded = true
        let kept = match.copies[0], compared = match.copies[95], next = match.copies[96]
        choices.compare(compared.path, in: match)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 640, pixelsHigh: 480,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0))
        let image = NSImage(size: .init(width: 640, height: 480))
        image.addRepresentation(bitmap)
        for copy in [kept, compared, next] {
            let request = DuplicatePreviewRequest(path: copy.path, logicalBytes: match.size, modified: copy.mtime,
                resultTime: result.time, stamp: copy.stamp).selectingResolution(.inspection)
            choices.previews.insert(image, detail: "640 × 480", for: request)
        }
        let (host, window) = AppLibraryFixture.mount(DuplicateComparisonWorkspace(result: result, matches: [match], choices: choices, reveal: { _ in }),
            size: CGSize(width: 1112, height: 700))
        defer { window.contentView = nil }
        func canvases() -> [DuplicateImageInspectionView] {
            AppLibraryFixture.views(host).compactMap { $0 as? DuplicateImageInspectionView }
        }
        let inputs = ["Show all copies", "Back to previews", "identical copies"]
        let before = try RenderedViewText.frames(in: host, labels: inputs)
        XCTAssertNotNil(before["Show all copies"])
        XCTAssertNil(before["Back to previews"])
        let heading = try XCTUnwrap(before["identical copies"]).insetBy(dx: -3, dy: -3)
        let topRect = host.isFlipped ? heading : CGRect(x: heading.minX, y: host.bounds.height - heading.maxY,
            width: heading.width, height: heading.height)
        func headingPixels() throws -> Data {
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            return try RenderedViewPixels.bytes(in: bitmap, pointSize: host.bounds.size, topRect: topRect)
        }
        let headingBefore = try headingPixels()
        let canvas = try XCTUnwrap(canvases().first { $0.scroll.accessibilityLabel() == "Image preview · Comparison copy" })
        canvas.scroll.zoom(by: 2)
        let zoom = canvas.scroll.magnification
        let canvasFrame = host.convert(canvas.bounds, from: canvas)

        choices.showingExpandedCopies = true
        host.layoutSubtreeIfNeeded()
        let listText = try RenderedViewText.frames(in: host, labels: inputs)
        XCTAssertNotNil(listText["Back to previews"])
        XCTAssertEqual(try headingPixels(), headingBefore)
        let outline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
        XCTAssertEqual(outline.numberOfRows, match.copies.count)
        XCTAssertEqual(outline.selectedRow, 95)
        XCTAssertTrue(outline.visibleRect.contains(outline.rect(ofRow: 95)))
        XCTAssertEqual(choices.comparison(in: match)?.path, compared.path)

        choices.showingExpandedCopies = false
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(canvases().contains { $0 === canvas })
        XCTAssertEqual(host.convert(canvas.bounds, from: canvas), canvasFrame)
        XCTAssertEqual(canvas.scroll.magnification, zoom, accuracy: 0.0001)
        XCTAssertFalse(canvas.scroll.isFitted)

        choices.showingExpandedCopies = true
        host.layoutSubtreeIfNeeded()
        let reopened = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
        reopened.selectRowIndexes([96], byExtendingSelection: false)
        XCTAssertEqual(choices.comparison(in: match)?.path, next.path)
        XCTAssertEqual(match.copyToKeep(preferred: choices.kept[match.id])?.path, kept.path)
        XCTAssertTrue(choices.comparisonExpanded)
        choices.resetResultChoices()
        XCTAssertFalse(choices.showingExpandedCopies)
        XCTAssertTrue(choices.comparisonExpanded)
    }

    func testSwappingKeepersPreservesTheMountedInspectedPairAndItsZoom() throws {
        let base = group(1)
        let copies = base.copies.enumerated().map { index, copy in
            DuplicateCopy(path: copy.path, mtime: copy.mtime, bytes: copy.bytes,
                          stamp: .init(dev: 1, ino: UInt64(index + 1), size: Int64(base.size), modified: 1, changed: 1, mode: 420, links: 1))
        }
        let group = DuplicateGroup(size: base.size, copies: copies)
        let result = DuplicateResult(root: "/SampleDisk", time: "2026-11-25T10:00:00Z", groups: [group])
        let choices = DuplicateChoices()
        choices.kept[group.id] = copies[1].path
        choices.compared[group.id] = copies[2].path
        for copy in copies {
            let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 640, pixelsHigh: 480,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0))
            let image = NSImage(size: .init(width: 640, height: 480)); image.addRepresentation(bitmap)
            let request = DuplicatePreviewRequest(path: copy.path, logicalBytes: group.size, modified: copy.mtime,
                resultTime: result.time, stamp: copy.stamp).selectingResolution(.inspection)
            choices.previews.insert(image, detail: "640 × 480", for: request)
        }
        let (host, window) = AppLibraryFixture.mount(DuplicateComparisonWorkspace(result: result, matches: [group], choices: choices, reveal: { _ in }),
            size: CGSize(width: 1112, height: 700))
        defer { window.contentView = nil }
        func canvases() -> [DuplicateImageInspectionView] {
            AppLibraryFixture.views(host).compactMap { $0 as? DuplicateImageInspectionView }
        }
        let selected = try XCTUnwrap(canvases().first { $0.scroll.accessibilityLabel() == "Image preview · Comparison copy" })
        let priorKeeper = try XCTUnwrap(canvases().first { $0.scroll.accessibilityLabel() == "Image preview · Kept copy" })
        selected.scroll.zoom(by: 2)
        let magnification = selected.scroll.magnification
        XCTAssertFalse(selected.scroll.isFitted)
        choices.keep(copies[2].path, in: group)
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(canvases().contains { $0 === selected })
        XCTAssertTrue(canvases().contains { $0 === priorKeeper })
        XCTAssertEqual(selected.scroll.accessibilityLabel(), "Image preview · Kept copy")
        XCTAssertEqual(priorKeeper.scroll.accessibilityLabel(), "Image preview · Comparison copy")
        XCTAssertEqual(selected.scroll.magnification, magnification, accuracy: 0.0001)
        XCTAssertFalse(selected.scroll.isFitted)
        let outline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
        let compared = try XCTUnwrap(outline.view(atColumn: 0, row: 1, makeIfNecessary: false) as? DuplicateCopyRowCell)
        let kept = try XCTUnwrap(outline.view(atColumn: 0, row: 2, makeIfNecessary: false) as? DuplicateCopyRowCell)
        XCTAssertFalse(compared.comparisonMarker.isHidden)
        XCTAssertTrue(kept.comparisonMarker.isHidden)
    }
    func testScopedRequestUsesExactlyTheChosenLocation() async throws {
        await DesktopTransport.shared.reset()
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture", session: URLSession(configuration: config))
        let store = EbbStore(); store.connection = .ready(client)
        await store.findDuplicates(minSize: 1_000_000, path: "/SampleDisk/Photos + Family")
        let sent = await DesktopTransport.shared.lastDuplicateRequest()
        XCTAssertEqual(sent, DuplicatesRequest(path: "/SampleDisk/Photos + Family", minSize: 1_000_000))
        await store.stop()
    }
    func testScopePresentationRejectsSiblingPrefixAndDoesNotFollowAcrossScanRoots() {
        XCTAssertTrue(DuplicateSearchScope.contains("/private/tmp/scan/Photos", in: "/tmp/scan"))
        XCTAssertFalse(DuplicateSearchScope.contains("/tmp/scanner/Photos", in: "/tmp/scan"))
        XCTAssertFalse(DuplicateSearchScope.contains("/tmp/scan/../elsewhere", in: "/tmp/scan"))
        let choices = DuplicateChoices(); choices.scopeRoot = "/scan"; choices.scopePath = "/scan/Photos"
        XCTAssertNil(choices.scope(for: "/different")); XCTAssertEqual(choices.scope(for: "/scan"), "/scan/Photos")
    }
    func testFolderPickerAliasesUseTheRecordedScanRootWithoutWideningScope() async throws {
        let selected = "/private/tmp/scan/Photos + Family/İstanbul 東京"
        let path = try XCTUnwrap(DuplicateSearchScope.pathInScan(selected, root: "/tmp/scan"))
        XCTAssertEqual(path, "/tmp/scan/Photos + Family/İstanbul 東京")
        XCTAssertEqual(DuplicateSearchScope.pathInScan("/var/folders/scan/PDFs", root: "/private/var/folders/scan"), "/private/var/folders/scan/PDFs")
        XCTAssertEqual(DuplicateSearchScope.pathInScan("/private/tmp/scan", root: "/tmp/scan"), "/tmp/scan")
        XCTAssertEqual(DuplicateSearchScope.pathInScan("/private/tmp/scan/Photos", root: "/tmp/scan/"), "/tmp/scan/Photos")
        XCTAssertEqual(DuplicateSearchScope.pathInScan("/Users/fixture", root: "/"), "/Users/fixture")
        for outside in ["/private/tmp/scanner/Photos", "/private/tmp/scan/../elsewhere", "/tmp/scan-link/Photos", "scan/Photos", "/tmp/scan/Photos\0"] {
            XCTAssertNil(DuplicateSearchScope.pathInScan(outside, root: "/tmp/scan"), outside)
        }
        await DesktopTransport.shared.reset()
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture", session: URLSession(configuration: config))
        let store = EbbStore(); store.connection = .ready(client)
        await store.findDuplicates(minSize: 1_000_000, path: path)
        let sent = await DesktopTransport.shared.lastDuplicateRequest()
        XCTAssertEqual(sent?.path, "/tmp/scan/Photos + Family/İstanbul 東京")
        await store.stop()
    }
    func testLeavingAComparisonReleasesItsOwnerWhilePreviewWorkIsPending() async {
        let gate = DuplicatePreviewGate()
        var state: DuplicatePreviewState? = DuplicatePreviewState(load: { _ in try await gate.load() })
        weak let released = state
        state?.start(.init(path: "/fixture.png", logicalBytes: 1, modified: 1, resultTime: "fixture"))
        await gate.waitUntilStarted()
        state = nil
        XCTAssertNil(released, "A pending preview must not retain a closed pane")
        await gate.release()
    }
    func testSearchProgressKeepsTheSameNativePanesAndFrames() throws {
        let store = try OverviewFixture.store(); store.section = .duplicates
        let result = DuplicateResult(root: "/SampleDisk", time: "2026-11-16T10:00:00Z", groups: [group(1)], minSize: 10_000_000, verification: "stable-files-v1")
        store.duplicates = DuplicatesState(result: result)
        let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store).buttonStyle(EbbButtonStyle()))
        defer { window.contentView = nil }
        let scrolls = AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }
        let frames = scrolls.map { $0.convert($0.bounds, to: host) }
        for (message, running, label) in [("Starting duplicate search…", false, "Starting search"), ("", true, "Comparing files"), ("Stopping duplicate search…", true, "Stopping"), ("", false, "Search stopped")] {
            store.busyAction = message.isEmpty ? nil : message
            store.duplicates = DuplicatesState(running: running, stopped: label == "Search stopped", result: result)
            host.layoutSubtreeIfNeeded()
            let labels = [label, "Last search"]
            let text = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(text[label], label) }
            let current = AppLibraryFixture.views(host)
            for (index, scroll) in scrolls.enumerated() {
                XCTAssertTrue(current.contains { $0 === scroll }); XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frames[index])
            }
        }
    }
    func testEngineStampIsDecodedWithoutChangingRemovalAuthority() throws {
        let data = Data(#"{"path":"/scan/photo.png","mtime":1700000000,"bytes":4096,"stamp":{"dev":42,"ino":9,"size":3000,"modified":1700000000000000123,"changed":1700000000000000456,"mode":420,"links":1}}"#.utf8)
        let copy = try JSONDecoder().decode(DuplicateCopy.self, from: data)
        XCTAssertEqual(copy.stamp?.modified, 1_700_000_000_000_000_123)
        let selection = DuplicateResult(root: "/scan", time: "shown", groups: [.init(size: 3000, copies: [copy, .init(path: "/scan/other.png")])]).removalSelection()
        let wire = try JSONSerialization.jsonObject(with: JSONEncoder().encode(selection)) as? [String: Any]
        XCTAssertEqual(Set(wire?.keys.map { $0 } ?? []), ["resultTime", "keepPaths"])
    }
    func testNativeComparisonLayoutsKeepBothCopiesReadableWithoutOuterScrolling() throws {
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            var compactPreviewHeight: CGFloat?
            for size in [CGSize(width: 1112, height: 704), CGSize(width: 1292, height: 864)] {
                let store = try OverviewFixture.store(); store.section = .duplicates
                let groups = (0..<30).map { group($0, stamped: true) }
                let timestamp = "2026-11-16T10:00:00Z"
                store.duplicates = DuplicatesState(result: .init(root: "/SampleDisk", time: timestamp, groups: groups, minSize: 10_000_000, verification: "stable-files-v1"))
                store.duplicateChoices.selectedGroupID = groups[0].id
                let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 30, pixelsHigh: 30,
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                    bytesPerRow: 0, bitsPerPixel: 0))
                let image = NSImage(size: NSSize(width: 30, height: 30))
                image.addRepresentation(bitmap)
                for copy in groups[0].copies.prefix(2) {
                    let key = DuplicatePreviewRequest(path: copy.path, logicalBytes: groups[0].size, modified: copy.mtime,
                        resultTime: timestamp, stamp: copy.stamp)
                    store.duplicateChoices.previews.insert(image, detail: "30 × 30", for: key)
                }
                let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper), size: size)
                defer { window.contentView = nil }; window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); host.layoutSubtreeIfNeeded()
                var words = try RenderedViewText.frames(in: host, labels: ["Duplicates", "Matching files", "Kept copy", "Compare with", "To remove", "Compared"])
                // The disabled native button is visible but whole-window OCR can
                // drop its last glyph. Recognize the unchanged label in its footer.
                let footer = CGRect(x: 0, y: host.bounds.height - 80, width: host.bounds.width, height: 80)
                words.merge(try RenderedViewText.frames(in: host, labels: ["Remove extras in 30 matches"], region: footer)) { _, new in new }
                let heading = CGRect(x: 335, y: 178, width: size.width - 359, height: 48)
                words.merge(try RenderedViewText.frames(in: host, labels: ["Remove 2 extra copies"], region: heading)) { _, new in new }
                for label in ["Duplicates", "Matching files", "Kept copy", "Compare with", "To remove", "Compared", "Remove 2 extra copies", "Remove extras in 30 matches"] { XCTAssertNotNil(words[label], label) }
                let outline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
                XCTAssertGreaterThanOrEqual(outline.enclosingScrollView?.contentSize.height ?? 0, 120, "At least two copies must fit at the supported minimum size")
                let lastRequiredRow = size.height > 704 ? 2 : 1
                let row = outline.rect(ofRow: lastRequiredRow)
                XCTAssertGreaterThan(row.height, 0)
                XCTAssertGreaterThanOrEqual(outline.visibleRect.maxY, row.maxY, "The actual last required copy row must fit without scrolling")
                let keptHeading = try XCTUnwrap(words["Kept copy"])
                let media = AppLibraryFixture.views(host).compactMap { $0 as? DuplicateImageInspectionView }
                XCTAssertEqual(media.count, 2)
                let previewHeight = try XCTUnwrap(media.map(\.bounds.height).min())
                if let compactPreviewHeight {
                    XCTAssertGreaterThanOrEqual(previewHeight - compactPreviewHeight, 90, "A taller window must give the paired media previews more room")
                } else { compactPreviewHeight = previewHeight }
                let comparedHeading = try XCTUnwrap(words["Compare with"])
                // OCR can include part of the leading symbol in its glyph bounds.
                // Use the two label midpoints to detect a displaced heading row.
                XCTAssertEqual(keptHeading.midY, comparedHeading.midY, accuracy: 3)
                let matches = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first { !($0 is NSOutlineView) })
                XCTAssertLessThanOrEqual(matches.tableColumns[0].width, (matches.enclosingScrollView?.contentSize.width ?? 0) + 1, "The filename column must fit, not clip its trailing text")
                if let directory = ProcessInfo.processInfo.environment["EBB_DUPLICATE_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("duplicates-\(Int(size.width))-\(name).png"))
                }
            }
        }
    }
}
