import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor final class DuplicateResultFilterTests: XCTestCase {
    private func result() -> DuplicateResult {
        .init(root: "/SampleDisk", time: "2026-11-16T10:00:00Z", groups: [
            .init(size: 10_000_000, copies: [.init(path: "/SampleDisk/Photos/Travel.JPG", bytes: 10_000_000), .init(path: "/SampleDisk/Archive/Travel.jpg", bytes: 10_000_000)]),
            .init(size: 20_000_000, copies: [.init(path: "/SampleDisk/Documents/Report.pdf", bytes: 20_000_000), .init(path: "/SampleDisk/Archive/Report.PDF", bytes: 20_000_000), .init(path: "/SampleDisk/Backups/Report.bin", bytes: 20_000_000)]),
            .init(size: 5_000_000, copies: [.init(path: "/SampleDisk/Archives/Project.zip", bytes: 5_000_000), .init(path: "/SampleDisk/Archive/Project.zip", bytes: 5_000_000)])
        ], minSize: 10_000_000, verification: "stable-files-v1")
    }
    func testTypesAndQueryKeepWholeGroupsEvenWhenAnIdenticalCopyHasAnotherExtension() {
        let result = result(), choices = DuplicateChoices()
        choices.category = .pdfs; choices.filter = "report.BIN"
        let shown = choices.resultFilter.groups(in: result, keeping: choices.kept)
        XCTAssertEqual(shown, [result.groups[1]])
        XCTAssertEqual(shown.first?.copies.count, 3)
        choices.category = .images
        XCTAssertTrue(choices.resultFilter.groups(in: result, keeping: choices.kept).isEmpty)
        choices.filter = ""; XCTAssertEqual(choices.resultFilter.groups(in: result, keeping: choices.kept), [result.groups[0]])
        choices.category = .other
        XCTAssertEqual(Set(choices.resultFilter.groups(in: result, keeping: choices.kept).map(\.id)), [result.groups[1].id, result.groups[2].id])
        choices.category = .all; choices.order = .name
        XCTAssertEqual(choices.resultFilter.groups(in: result, keeping: choices.kept).map(\.id), [result.groups[2].id, result.groups[1].id, result.groups[0].id])
        choices.order = .copies
        XCTAssertEqual(choices.resultFilter.groups(in: result, keeping: choices.kept).first?.id, result.groups[1].id)
    }
    func testFilterChangesDoNotEraseKeepChoicesAndScopedReviewHasNoHiddenMatches() {
        let result = result(), choices = DuplicateChoices()
        choices.kept = [result.groups[0].id: result.groups[0].copies[1].path, result.groups[1].id: result.groups[1].copies[2].path]
        let before = choices.kept
        choices.category = .pdfs
        let visible = choices.resultFilter.groups(in: result, keeping: choices.kept)
        let selection = result.removalSelection(keeping: choices.kept, including: Set(visible.map(\.id)))
        XCTAssertEqual(selection.keepPaths, ["/SampleDisk/Backups/Report.bin"])
        choices.filter = "no-such-file"
        XCTAssertTrue(result.removalSelection(keeping: choices.kept, including: Set(choices.resultFilter.groups(in: result, keeping: choices.kept).map(\.id))).keepPaths.isEmpty)
        choices.filter = ""; choices.category = .all
        XCTAssertEqual(choices.kept, before)
        XCTAssertEqual(result.removalSelection(keeping: choices.kept).keepPaths.count, 3)
    }
    func testNativeListPreservesItsAnchorAndSelectionIdentityWhenOrderChanges() throws {
        let result = result(), choices = DuplicateChoices()
        // Use the same state as the native representable, including keeper changes.
        let view = DuplicateMatchList(groups: result.groups, choices: choices)
        let (host, window) = AppLibraryFixture.mount(view, size: .init(width: 300, height: 100))
        defer { window.contentView = nil }
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first)
        let native = try XCTUnwrap(table.delegate as? DuplicateMatchListCoordinator)
        table.selectRowIndexes([1], byExtendingSelection: false)
        XCTAssertEqual(choices.selectedGroupID, result.groups[1].id)
        table.scroll(NSPoint(x: 0, y: table.rowHeight))
        native.update([result.groups[2], result.groups[0], result.groups[1]])
        XCTAssertEqual(table.selectedRow, 2)
        XCTAssertGreaterThan(table.visibleRect.minY, table.rowHeight)
        choices.kept[result.groups[1].id] = result.groups[1].copies[2].path
        native.update([result.groups[1]])
        XCTAssertEqual(table.selectedRow, 0)
        XCTAssertEqual(table.visibleRect.minY, 0)
        XCTAssertEqual(choices.kept[result.groups[1].id], result.groups[1].copies[2].path)
    }
    func testNativeMatchRowsShowFolderContextSeparatelyFromSpaceAndDoNotOverlap() throws {
        let result = result(), choices = DuplicateChoices()
        let (host, window) = AppLibraryFixture.mount(DuplicateMatchList(groups: result.groups, choices: choices), size: .init(width: 260, height: 300))
        defer { window.contentView = nil }
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first)
        let cell = try XCTUnwrap(table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? DuplicateMatchCell)
        cell.layoutSubtreeIfNeeded()
        XCTAssertEqual(cell.name.stringValue, "Travel.JPG")
        XCTAssertEqual(cell.folder.stringValue, "Photos")
        XCTAssertEqual(cell.summary.stringValue, "2 copies · 10 MB extra")
        XCTAssertLessThan(cell.summary.frame.maxY, cell.folder.frame.minY)
        XCTAssertLessThan(cell.folder.frame.maxY, cell.name.frame.minY)
        XCTAssertLessThanOrEqual(cell.name.frame.maxY, table.rowHeight)
        XCTAssertLessThanOrEqual(cell.summary.frame.maxX, cell.bounds.width)
    }
    func testMountedFiltersKeepPairedPreviewsAndFooterInPlace() throws {
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let store = try OverviewFixture.store(); store.section = .duplicates
            store.duplicates = DuplicatesState(result: result())
            let defaults = try XCTUnwrap(UserDefaults(suiteName: "ebb-duplicate-filter-" + UUID().uuidString))
            defaults.set(true, forKey: "duplicates.comparison")
            let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store).defaultAppStorage(defaults).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
            defer { window.contentView = nil }
            window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua)
            host.layoutSubtreeIfNeeded()
            let outline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
            let pane = try XCTUnwrap(outline.enclosingScrollView)
            let initial = pane.convert(pane.bounds, to: host)
            store.duplicateChoices.category = .images; host.layoutSubtreeIfNeeded()
            let labels = try RenderedViewText.frames(in: host, labels: ["Kept copy", "Compare with", "All copies", "Review 1 extra copy", "Matching files", "2 identical copies"])
            for label in ["Kept copy", "Compare with", "All copies", "Review 1 extra copy", "Matching files", "2 identical copies"] { XCTAssertNotNil(labels[label], label) }
            let topEdges = try RenderedHeadingPixels.topEdges(in: host, headings: ["Matching files", "2 identical copies"].map { try XCTUnwrap(labels[$0]) })
            XCTAssertEqual(topEdges[0], topEdges[1], accuracy: 1, "Adjacent pane titles share a rendered baseline")
            let footer = CGRect(x: 0, y: host.bounds.height - 80, width: host.bounds.width, height: 80)
            let words = try RenderedViewText.frames(in: host, labels: ["1 of 3 matches", "Review filtered matches"], region: footer)
            XCTAssertNotNil(words["1 of 3 matches"]); XCTAssertNotNil(words["Review filtered matches"])
            XCTAssertEqual(outline.numberOfRows, 2)
            XCTAssertEqual(pane.convert(pane.bounds, to: host), initial, "Viewport stays fixed while document row count changes")
            if let directory = ProcessInfo.processInfo.environment["EBB_DUPLICATE_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("duplicate-filter-\(name).png"))
            }
            defaults.set(false, forKey: "duplicates.comparison"); host.layoutSubtreeIfNeeded()
            let grouped = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
            XCTAssertEqual(grouped.numberOfRows, 3, "Groups also uses the exact filtered subset: heading plus two copies")
            if let directory = ProcessInfo.processInfo.environment["EBB_DUPLICATE_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("duplicate-filter-groups-\(name).png"))
            }
        }
    }

    func testFilteringAndOrderingTwoThousandMatchesReportsBoundedWork() {
        let groups: [DuplicateGroup] = (0..<2000).map { position -> DuplicateGroup in
            let index = (position * 1531) % 2000
            let bytes = UInt64(index + 1) * 1000
            let copies: [DuplicateCopy] = [
                DuplicateCopy(path: "/scan/Photos/Travel \(index).jpg", bytes: bytes),
                DuplicateCopy(path: "/scan/Archive/Travel \(index).jpg", bytes: bytes)]
            return DuplicateGroup(size: bytes, copies: copies)
        }
        let result = DuplicateResult(root: "/scan", time: "fixture", groups: groups)
        for order in DuplicateMatchOrder.allCases {
            let filter = DuplicateResultFilter(query: "travel", category: .images, order: order)
            var samples: [Double] = []
            for _ in 0..<15 {
                let start = CFAbsoluteTimeGetCurrent()
                let visible = filter.groups(in: result, keeping: [:])
                samples.append((CFAbsoluteTimeGetCurrent() - start) * 1000)
                XCTAssertEqual(visible.count, 2000)
            }
            samples.sort()
            print("DUPLICATE_FILTER order=\(order.rawValue) groups=2000 medianMs=\(samples[7]) maxMs=\(samples.last ?? 0)")
        }
        let cache = DuplicateResultProjectionCache(), filter = DuplicateResultFilter(query: "travel", category: .images, order: .name)
        _ = cache.groups(in: result, filter: filter, keeping: [:])
        let start = CFAbsoluteTimeGetCurrent()
        for _ in 0..<1000 { XCTAssertEqual(cache.groups(in: result, filter: filter, keeping: [:]).count, 2000) }
        XCTAssertEqual(cache.buildCount, 1)
        print("DUPLICATE_FILTER_CACHE groups=2000 repeats=1000 totalMs=\((CFAbsoluteTimeGetCurrent() - start) * 1000) builds=\(cache.buildCount)")
    }

    func testProjectionCacheInvalidatesEveryRelevantInputAndClearReleasesItsSnapshot() {
        let result = result(), cache = DuplicateResultProjectionCache(), choices = DuplicateChoices()
        let original = cache.groups(in: result, filter: choices.resultFilter, keeping: choices.kept)
        choices.selectedGroupID = result.groups[0].id
        choices.compared[result.groups[0].id] = result.groups[0].copies[1].path
        XCTAssertEqual(cache.groups(in: result, filter: choices.resultFilter, keeping: choices.kept), original)
        XCTAssertEqual(cache.buildCount, 1)
        choices.category = .pdfs
        XCTAssertEqual(cache.groups(in: result, filter: choices.resultFilter, keeping: choices.kept), [result.groups[1]])
        choices.filter = "no-match"
        XCTAssertTrue(cache.groups(in: result, filter: choices.resultFilter, keeping: choices.kept).isEmpty)
        choices.order = .name
        _ = cache.groups(in: result, filter: choices.resultFilter, keeping: choices.kept)
        choices.kept[result.groups[1].id] = result.groups[1].copies[2].path
        _ = cache.groups(in: result, filter: choices.resultFilter, keeping: choices.kept)
        let replacement = DuplicateResult(root: result.root, time: result.time, groups: [result.groups[0]])
        choices.filter = ""; choices.category = .all
        XCTAssertEqual(cache.groups(in: replacement, filter: choices.resultFilter, keeping: choices.kept), [result.groups[0]])
        XCTAssertEqual(cache.buildCount, 6, "Same timestamp is insufficient: changed group contents must invalidate")
        cache.clear()
        XCTAssertEqual(cache.groups(in: replacement, filter: choices.resultFilter, keeping: choices.kept), [result.groups[0]])
        XCTAssertEqual(cache.buildCount, 7)
    }
}
