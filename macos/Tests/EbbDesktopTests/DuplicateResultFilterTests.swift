import AppKit
import Darwin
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
        let result = result(), choices = DuplicateChoices(), cache = DuplicateResultProjectionCache()
        choices.category = .pdfs; choices.filter = "report.BIN"
        let shown = cache.project(result, filter: choices.resultFilter, keeping: choices.kept).groups
        XCTAssertEqual(shown, [result.groups[1]])
        XCTAssertEqual(shown.first?.copies.count, 3)
        choices.category = .images
        XCTAssertTrue(cache.project(result, filter: choices.resultFilter, keeping: choices.kept).groups.isEmpty)
        choices.filter = ""; XCTAssertEqual(cache.project(result, filter: choices.resultFilter, keeping: choices.kept).groups, [result.groups[0]])
        choices.category = .other
        XCTAssertEqual(Set(cache.project(result, filter: choices.resultFilter, keeping: choices.kept).groups.map(\.id)), [result.groups[1].id, result.groups[2].id])
        choices.category = .all; choices.order = .name
        XCTAssertEqual(cache.project(result, filter: choices.resultFilter, keeping: choices.kept).groups.map(\.id), [result.groups[2].id, result.groups[1].id, result.groups[0].id])
        choices.order = .copies
        XCTAssertEqual(cache.project(result, filter: choices.resultFilter, keeping: choices.kept).groups.first?.id, result.groups[1].id)
    }
    func testFilterChangesDoNotEraseKeepChoicesAndScopedReviewHasNoHiddenMatches() {
        let result = result(), choices = DuplicateChoices(), cache = DuplicateResultProjectionCache()
        choices.kept = [result.groups[0].id: result.groups[0].copies[1].path, result.groups[1].id: result.groups[1].copies[2].path]
        let before = choices.kept
        choices.category = .pdfs
        let visible = cache.project(result, filter: choices.resultFilter, keeping: choices.kept).groups
        let selection = result.removalSelection(keeping: choices.kept, including: Set(visible.map(\.id)))
        XCTAssertEqual(selection.keepPaths, ["/SampleDisk/Backups/Report.bin"])
        choices.filter = "no-such-file"
        XCTAssertTrue(result.removalSelection(keeping: choices.kept, including: Set(cache.project(result, filter: choices.resultFilter, keeping: choices.kept).groups.map(\.id))).keepPaths.isEmpty)
        choices.filter = ""; choices.category = .all
        XCTAssertEqual(choices.kept, before)
        XCTAssertEqual(result.removalSelection(keeping: choices.kept).keepPaths.count, 3)
    }
    func testReturningToLargeResultsUsesThePreparedFilteredListOnFirstLayout() async throws {
        let groups = (1...160).map { index in
            DuplicateGroup(size: 120_000_000, copies: [
                .init(path: "/SampleDisk/Active/Clip-\(index).mov", bytes: 120_000_000),
                .init(path: "/SampleDisk/Archive/Clip-\(index).mov", bytes: 120_000_000),
            ])
        }
        let store = try OverviewFixture.store()
        store.section = .duplicates
        let result = DuplicateResult(root: "/SampleDisk", time: "large saved result",
                                     groups: groups, verification: "stable-files-v1")
        store.duplicates = .init(result: result)
        let choices = store.duplicateChoices
        choices.filter = "archive/clip-1"
        let expected = groups.filter { $0.copies[1].path.contains("/Clip-1") }
        let selected = try XCTUnwrap(expected.last)
        let suite = "ebb-duplicate-return-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "duplicates.comparison")
        let size = CGSize(width: 1112, height: 704)
        let appearance = NSAppearance(named: .aqua)
        let (initial, initialWindow) = AppLibraryFixture.mount(
            ExactDuplicatesView(store: store).defaultAppStorage(defaults).environment(\.colorScheme, .light),
            size: size, appearance: appearance)
        defer { initialWindow.contentView = nil }
        func rail(in host: NSView) -> NSTableView? {
            AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first { !($0 is NSOutlineView) }
        }
        let deadline = ContinuousClock.now + .seconds(3)
        while rail(in: initial)?.numberOfRows != expected.count, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
            initial.layoutSubtreeIfNeeded()
        }
        XCTAssertEqual(try XCTUnwrap(rail(in: initial)).numberOfRows, expected.count)
        let preparationCount = choices.resultProjection.buildCount
        XCTAssertEqual(preparationCount, 1)
        choices.focus(selected)
        initialWindow.contentView = nil

        store.section = .overview
        store.section = .duplicates
        let (returned, returnedWindow) = AppLibraryFixture.mount(
            ExactDuplicatesView(store: store).defaultAppStorage(defaults).environment(\.colorScheme, .light),
            size: size, appearance: appearance)
        defer { returnedWindow.contentView = nil }
        let list = try XCTUnwrap(rail(in: returned), "The first layout on return should already contain the prepared matches")
        XCTAssertEqual(list.numberOfRows, expected.count)
        XCTAssertEqual(Set(AppLibraryFixture.views(returned).compactMap { ($0 as? DuplicateCaptionView)?.path }),
                       Set(selected.copies.map(\.path)))
        XCTAssertEqual(choices.resultProjection.buildCount, preparationCount)
        if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
            let bitmap = try XCTUnwrap(returned.bitmapImageRepForCachingDisplay(in: returned.bounds))
            returned.cacheDisplay(in: returned.bounds, to: bitmap)
            let output = URL(fileURLWithPath: directory).appendingPathComponent("duplicates-return-first-layout.png")
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: output)
        }
        returnedWindow.contentView = nil
        let request = DuplicateProjectionRequest(result: result, filter: choices.resultFilter)
        XCTAssertTrue(choices.resultProjection.isCurrent(request))
        store.duplicates = nil
        XCTAssertFalse(choices.resultProjection.isCurrent(request), "Removing the result must also retire the prepared list")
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

    func testSearchingForAThirdCopyShowsItsLocationInTheRailAndComparison() throws {
        let scan = result()
        let group = scan.groups[1]
        let store = try OverviewFixture.store()
        store.section = .duplicates
        store.duplicates = DuplicatesState(result: scan)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "ebb-duplicate-filter-copy-" + UUID().uuidString))
        defaults.set(true, forKey: "duplicates.comparison")
        let view = DuplicatesView(store: store).defaultAppStorage(defaults).buttonStyle(EbbButtonStyle())
        let (host, window) = AppLibraryFixture.mount(view, size: .init(width: 1112, height: 704))
        defer { window.contentView = nil }
        store.duplicateChoices.filter = "backups/report.BIN"
        host.layoutSubtreeIfNeeded()

        let tables = AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }
        let rail = try XCTUnwrap(tables.first { !($0 is NSOutlineView) })
        let cell = try XCTUnwrap(rail.view(atColumn: 0, row: 0, makeIfNecessary: true) as? DuplicateMatchCell)
        XCTAssertEqual(cell.name.stringValue, "Report.bin")
        XCTAssertEqual(cell.folder.stringValue, "Backups")
        let captions = AppLibraryFixture.views(host).compactMap { $0 as? DuplicateCaptionView }
        XCTAssertEqual(Set(captions.map(\.path)), [group.copies[0].path, group.copies[2].path])
        let copies = try XCTUnwrap(tables.compactMap { $0 as? DuplicateOutlineView }.first)
        XCTAssertEqual(copies.numberOfRows, 3)
        let compared = try XCTUnwrap(copies.view(atColumn: 0, row: 2, makeIfNecessary: true) as? DuplicateCopyRowCell)
        XCTAssertFalse(compared.comparisonMarker.isHidden)
        XCTAssertTrue(cell.toolTip?.hasSuffix(group.copies[2].path) == true)
        let viewport = try XCTUnwrap(copies.enclosingScrollView)
        let before = viewport.convert(viewport.bounds, to: host)

        store.duplicateChoices.filter = "archive/report.pdf"
        host.layoutSubtreeIfNeeded()
        let updated = try XCTUnwrap(rail.view(atColumn: 0, row: 0, makeIfNecessary: true) as? DuplicateMatchCell)
        XCTAssertEqual(updated.folder.stringValue, "Archive")
        XCTAssertTrue(compared.comparisonMarker.isHidden)
        XCTAssertEqual(viewport.convert(viewport.bounds, to: host), before)
        XCTAssertTrue(store.duplicateChoices.kept.isEmpty)

        defaults.set(false, forKey: "duplicates.comparison")
        host.layoutSubtreeIfNeeded()
        let groups = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
        XCTAssertEqual(groups.numberOfRows, 4)
        XCTAssertTrue((groups.view(atColumn: 0, row: 0, makeIfNecessary: true) as? DuplicateFileNameCell)?.toolTip?.hasSuffix(group.copies[1].path) == true)
        store.duplicateChoices.filter = "backups/report.BIN"
        host.layoutSubtreeIfNeeded()
        let header = try XCTUnwrap(groups.view(atColumn: 0, row: 0, makeIfNecessary: true) as? DuplicateFileNameCell)
        XCTAssertEqual(header.name.stringValue, "Report.bin")
        XCTAssertTrue(header.location.stringValue.hasSuffix("Backups"))
    }

    func testTwoMatchingLocationsCompareTheHitThatIsNotAlreadyKept() throws {
        let name = "Session delivery — İstanbul 東京.pdf"
        let locations = ["Final Masters/Delivery A", "Cold Archive", "Final Masters/Delivery B"]
        let group = DuplicateGroup(size: 12_000_000, copies: locations.map {
            DuplicateCopy(path: "/SampleDisk/" + $0 + "/" + name, bytes: 12_000_000)
        })
        let store = try OverviewFixture.store()
        store.section = .duplicates
        store.duplicates = .init(result: .init(root: "/SampleDisk", time: "two hits", groups: [group], verification: "stable-files-v1"))
        let suite = "ebb.duplicate-multi-hit." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(true, forKey: "duplicates.comparison")
        defer { defaults.removePersistentDomain(forName: suite) }
        store.duplicateChoices.filter = "final masters"
        let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store).defaultAppStorage(defaults)
            .buttonStyle(EbbButtonStyle()), size: CGSize(width: 1112, height: 704))
        defer { window.contentView = nil }

        let views = AppLibraryFixture.views(host)
        XCTAssertEqual(Set(views.compactMap { ($0 as? DuplicateCaptionView)?.path }),
                       [group.copies[0].path, group.copies[2].path])
        let outline = try XCTUnwrap(views.compactMap { $0 as? DuplicateOutlineView }.first)
        let matchingCopy = try XCTUnwrap(outline.view(atColumn: 0, row: 2, makeIfNecessary: true) as? DuplicateCopyRowCell)
        XCTAssertFalse(matchingCopy.comparisonMarker.isHidden)
        XCTAssertEqual(outline.numberOfRows, 3)
        let choices = store.duplicateChoices
        let viewport = try XCTUnwrap(outline.enclosingScrollView)
        let frame = viewport.convert(viewport.bounds, to: host)
        choices.focus(group, copy: group.copies[1].path)
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(matchingCopy.comparisonMarker.isHidden)
        XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["Compare filter match"])["Compare filter match"])
        XCTAssertEqual(Set(AppLibraryFixture.views(host).compactMap { ($0 as? DuplicateCaptionView)?.path }),
                       [group.copies[0].path, group.copies[1].path])

        choices.followFilter(in: group, revision: choices.resultRevision)
        host.layoutSubtreeIfNeeded()
        XCTAssertFalse(matchingCopy.comparisonMarker.isHidden)
        XCTAssertEqual(viewport.convert(viewport.bounds, to: host), frame)
        XCTAssertTrue(choices.kept.isEmpty)
        XCTAssertEqual(store.displayedDuplicates?.result?.removalSelection().keepPaths, [group.copies[0].path])
    }

    func testSearchChangesTheDefaultComparisonAndLeavesReviewAuthorityWithTheKeeper() throws {
        let scan = result(), group = scan.groups[1], choices = DuplicateChoices()
        let hit = group.copies[2].path
        let filterHit = DuplicateFilterHit(first: hit, second: nil)
        let revision = choices.resultRevision
        XCTAssertEqual(choices.comparisonPair(in: group, filterHit: filterHit)?.position, 2)
        choices.stepComparison(in: group, forward: false, revision: revision, filterHit: filterHit)
        XCTAssertEqual(choices.comparisonPair(in: group, filterHit: filterHit)?.compared.path, group.copies[1].path)
        XCTAssertEqual(scan.removalSelection(keeping: choices.kept, including: [group.id]).keepPaths, [group.copies[0].path])

        choices.compared.removeAll()
        choices.keep(hit, in: group, filterHit: filterHit)
        let swapped = try XCTUnwrap(choices.comparisonPair(in: group, filterHit: filterHit))
        XCTAssertEqual(swapped.kept.path, hit)
        XCTAssertEqual(swapped.compared.path, group.copies[0].path)
        XCTAssertEqual(scan.removalSelection(keeping: choices.kept, including: [group.id]).keepPaths, [hit])
    }

    func testKeeperChangesUpdateOnlyTheNativeRowsWithDifferentEstimates() throws {
        let choices = DuplicateChoices()
        let group = DuplicateGroup(size: 10_000_000, copies: [
            .init(path: "/scan/Original", bytes: 10_000_000),
            .init(path: "/scan/Backup", bytes: 10_000_000),
            .init(path: "/scan/Clone", bytes: 1_000_000)
        ])
        let groups = [result().groups[0], group]
        let table = MatchReloadRecordingTable()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = table
        defer { window.contentView = nil }
        let native = DuplicateMatchListCoordinator(choices: choices)
        table.addTableColumn(NSTableColumn(identifier: .init("match")))
        table.dataSource = native
        table.delegate = native
        native.table = table
        choices.selectedGroupID = group.id

        native.update(groups)
        window.layoutIfNeeded()
        XCTAssertNotNil(table.rowView(atRow: 1, makeIfNecessary: true))
        let initialLoads = table.fullReloads
        choices.kept[group.id] = group.copies[1].path
        native.update(groups)
        XCTAssertEqual(table.fullReloads, initialLoads)
        XCTAssertTrue(table.updatedRows.isEmpty)
        choices.kept[group.id] = group.copies[2].path
        native.update(groups)
        XCTAssertEqual(table.fullReloads, initialLoads)
        XCTAssertEqual(table.updatedRows, [1])
        XCTAssertEqual(table.selectedRow, 1)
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
            let labels = try RenderedViewText.frames(in: host, labels: ["Kept copy", "Compare with", "To remove", "Remove 1 extra copy", "Matching files", "2 identical copies"])
            for label in ["Kept copy", "Compare with", "To remove", "Remove 1 extra copy", "Matching files", "2 identical copies"] { XCTAssertNotNil(labels[label], label) }
            let topEdges = try RenderedHeadingPixels.topEdges(in: host, headings: ["Matching files", "2 identical copies"].map { try XCTUnwrap(labels[$0]) })
            XCTAssertEqual(topEdges[0], topEdges[1], accuracy: 1, "Adjacent pane titles share a rendered baseline")
            let footer = CGRect(x: 0, y: host.bounds.height - 80, width: host.bounds.width, height: 80)
            let words = try RenderedViewText.frames(in: host, labels: ["1 of 3 matches", "Remove extras in 1 visible match"], region: footer)
            let summary = try XCTUnwrap(words["1 of 3 matches"])
            let review = try XCTUnwrap(words["Remove extras in 1 visible match"])
            XCTAssertLessThan(summary.maxX, review.minX)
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
                let visible = DuplicateResultProjectionCache().project(result, filter: filter, keeping: [:]).groups
                samples.append((CFAbsoluteTimeGetCurrent() - start) * 1000)
                XCTAssertEqual(visible.count, 2000)
            }
            samples.sort()
            print("DUPLICATE_FILTER order=\(order.rawValue) groups=2000 medianMs=\(samples[7]) maxMs=\(samples.last ?? 0)")
        }
        let cache = DuplicateResultProjectionCache(), filter = DuplicateResultFilter(query: "travel", category: .images, order: .name)
        _ = cache.project(result, filter: filter, keeping: [:]).groups
        let start = CFAbsoluteTimeGetCurrent()
        for _ in 0..<1000 { XCTAssertEqual(cache.project(result, filter: filter, keeping: [:]).groups.count, 2000) }
        XCTAssertEqual(cache.buildCount, 1)
        print("DUPLICATE_FILTER_CACHE groups=2000 repeats=1000 totalMs=\((CFAbsoluteTimeGetCurrent() - start) * 1000) builds=\(cache.buildCount)")
    }

    func testProjectionCacheInvalidatesEveryRelevantInputAndClearReleasesItsSnapshot() {
        let result = result(), cache = DuplicateResultProjectionCache(), choices = DuplicateChoices()
        let original = cache.project(result, filter: choices.resultFilter, keeping: choices.kept).groups
        choices.selectedGroupID = result.groups[0].id
        choices.compared[result.groups[0].id] = result.groups[0].copies[1].path
        XCTAssertEqual(cache.project(result, filter: choices.resultFilter, keeping: choices.kept).groups, original)
        XCTAssertEqual(cache.buildCount, 1)
        choices.category = .pdfs
        XCTAssertEqual(cache.project(result, filter: choices.resultFilter, keeping: choices.kept).groups, [result.groups[1]])
        choices.filter = "no-match"
        XCTAssertTrue(cache.project(result, filter: choices.resultFilter, keeping: choices.kept).groups.isEmpty)
        choices.order = .name
        _ = cache.project(result, filter: choices.resultFilter, keeping: choices.kept).groups
        choices.kept[result.groups[1].id] = result.groups[1].copies[2].path
        _ = cache.project(result, filter: choices.resultFilter, keeping: choices.kept).groups
        let replacement = DuplicateResult(root: result.root, time: result.time, groups: [result.groups[0]])
        choices.filter = ""; choices.category = .all
        XCTAssertEqual(cache.project(replacement, filter: choices.resultFilter, keeping: choices.kept).groups, [result.groups[0]])
        XCTAssertEqual(cache.buildCount, 5, "Same timestamp is insufficient: changed group contents must invalidate")
        cache.clear()
        XCTAssertEqual(cache.project(replacement, filter: choices.resultFilter, keeping: choices.kept).groups, [result.groups[0]])
        XCTAssertEqual(cache.buildCount, 6)
    }

    func testLargeKeeperChangeBenchmark() throws {
        guard ProcessInfo.processInfo.environment["EBB_DUPLICATE_KEEPER_BENCH"] == "1" else {
            throw XCTSkip("Enable the paired keeper projection benchmark explicitly.")
        }
        let count = 16_384
        let target = count / 2
        let repetitions = 96
        for (name, order, gap) in [("name", DuplicateMatchOrder.name, UInt64(16)),
                                   ("space-stable", .space, 16),
                                   ("space-close", .space, 6_160),
                                   ("space-far", .space, 3_500_000)] {
            let groups = (0..<count).map { index in
                let allocated = UInt64(index) * 512 + 5_000_000
                return DuplicateGroup(size: allocated, copies: [
                    .init(path: "/scan/Primary/Project-\(index).mov", bytes: allocated),
                    .init(path: "/scan/Archive/Project-\(index).mov", bytes: allocated - (index == target ? gap : 16))
                ])
            }
            let result = DuplicateResult(root: "/scan", time: "keeper-benchmark", groups: groups)
            let filter = DuplicateResultFilter(query: "", category: .all, order: order)
            let choices = [groups[target].id: groups[target].copies[1].path]
            let cache = DuplicateResultProjectionCache()
            let prepareStart = ProcessInfo.processInfo.systemUptime
            let initial = cache.project(result, filter: filter, keeping: [:])
            let prepareMS = (ProcessInfo.processInfo.systemUptime - prepareStart) * 1000
            let alternate = cache.project(result, filter: filter, keeping: choices)
            let changedIndex = try XCTUnwrap(alternate.groups.firstIndex(of: groups[target]))
            let originalIndex = try XCTUnwrap(initial.groups.firstIndex(of: groups[target]))
            let fresh = PreparedDuplicateProjection(.init(result: result, filter: filter), keeping: choices, checkCancellation: {}).projection
            XCTAssertEqual(alternate.groups, fresh.groups)
            XCTAssertEqual(alternate.extraBytes, initial.extraBytes + gap)
            XCTAssertEqual(alternate.extraCopyCount, initial.extraCopyCount)

            let cpu = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
            let started = ProcessInfo.processInfo.systemUptime
            var checksum: UInt64 = 0
            for index in 0..<repetitions {
                checksum += cache.project(result, filter: filter, keeping: index.isMultiple(of: 2) ? [:] : choices).extraBytes
            }
            let wall = (ProcessInfo.processInfo.systemUptime - started) * 1000
            let cpuMS = Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - cpu) / 1_000_000
            XCTAssertEqual(checksum, (initial.extraBytes + alternate.extraBytes) * UInt64(repetitions / 2))
            XCTAssertEqual(cache.buildCount, 1)
            print("KEEPER_BENCH workload=\(name) groups=\(count) updates=\(repetitions) rankChange=\(abs(originalIndex - changedIndex)) prepareMS=\(prepareMS) wallMS=\(wall) cpuMS=\(cpuMS) checksum=\(checksum)")
        }
    }

    func testKeepChangesAdjustTheExactEstimateAndOnlyReorderBySpace() {
        let group = DuplicateGroup(size: 10, copies: [
            .init(path: "/scan/A", bytes: 10),
            .init(path: "/scan/Alt/A", bytes: 10),
            .init(path: "/scan/Clone/A", bytes: 1)
        ])
        let larger = DuplicateGroup(size: 15, copies: [
            .init(path: "/scan/B", bytes: 15), .init(path: "/scan/Alt/B", bytes: 15)
        ])
        let result = DuplicateResult(root: "/scan", time: "fixture", groups: [group, larger])
        let cache = DuplicateResultProjectionCache()
        for order in DuplicateMatchOrder.allCases {
            let filter = DuplicateResultFilter(query: "", category: .all, order: order)
            let initial = cache.project(result, filter: filter, keeping: [:])
            let builds = cache.buildCount
            XCTAssertEqual(initial.extraCopyCount, 3)
            XCTAssertEqual(initial.extraBytes, 26)
            XCTAssertEqual(initial.groups, order == .space ? [larger, group] : [group, larger])
            let equal = cache.project(result, filter: filter, keeping: [group.id: group.copies[1].path])
            XCTAssertEqual(equal.groups, initial.groups)
            XCTAssertEqual(equal.extraBytes, initial.extraBytes)
            let changed = cache.project(result, filter: filter, keeping: [group.id: group.copies[2].path])
            XCTAssertEqual(changed.groups, [group, larger])
            XCTAssertEqual(changed.extraBytes, 35)
            XCTAssertEqual(changed.extraCopyCount, initial.extraCopyCount)
            let reset = cache.project(result, filter: filter, keeping: [:])
            XCTAssertEqual(reset.groups, initial.groups)
            XCTAssertEqual(reset.extraBytes, initial.extraBytes)
            XCTAssertEqual(cache.buildCount, builds)
        }
    }

    func testFilteredKeeperChangesAndRepeatedIDsPreserveTheRecordedScope() {
        let copies: [DuplicateCopy] = [.init(path: "/scan/A", bytes: 10), .init(path: "/scan/Only JPG.jpg", bytes: 1)]
        let first = DuplicateGroup(size: 10, copies: copies)
        let second = DuplicateGroup(size: 10, copies: [copies[0], .init(path: "/scan/Only PDF.pdf", bytes: 2)])
        let result = DuplicateResult(root: "/scan", time: "fixture", groups: [first, second])
        let cache = DuplicateResultProjectionCache()
        let firstChoice = [first.id: copies[1].path]
        let all = DuplicateResultFilter(query: "", category: .all, order: .space)
        XCTAssertEqual(cache.project(result, filter: all, keeping: [:]).groups, [second, first])
        let changed = cache.project(result, filter: all, keeping: firstChoice)
        XCTAssertEqual(changed.groups, [first, second])
        XCTAssertEqual(changed.extraBytes, 12)
        let pdf = DuplicateResultFilter(query: "only", category: .pdfs, order: .name)
        let filtered = cache.project(result, filter: pdf, keeping: firstChoice)
        XCTAssertEqual(filtered.groups, [second])
        XCTAssertEqual(filtered.extraBytes, 2)
    }

    func testKeeperRankMovesAndRollbacksAgreeWithAFreshFilter() {
        let groups = (0..<64).map { index in
            let bytes = UInt64(index * 7 + 1000)
            return DuplicateGroup(size: bytes, copies: [
                .init(path: "/scan/Main/Project \(index).mov", bytes: bytes + (index.isMultiple(of: 3) ? 77 : 7)),
                .init(path: "/scan/Originals/Project \(index).mov", bytes: bytes)
            ])
        }
        let result = DuplicateResult(root: "/scan", time: "ranking", groups: groups)
        func keeping(_ indices: [Int]) -> [String: String] {
            Dictionary(uniqueKeysWithValues: indices.map { (groups[$0].id, groups[$0].copies[1].path) })
        }
        for order in DuplicateMatchOrder.allCases {
            let filter = DuplicateResultFilter(query: "Project", category: .all, order: order)
            let request = DuplicateProjectionRequest(result: result, filter: filter)
            let cache = DuplicateResultProjectionCache()
            for indices in [[], [2], [2, 6, 63], [6], [6, 1], [0, 30, 63], [], [63]] {
                let choices = keeping(indices)
                let incremental = cache.project(result, filter: filter, keeping: choices)
                let rebuilt = PreparedDuplicateProjection(request, keeping: choices, checkCancellation: {}).projection
                XCTAssertEqual(incremental.groups, rebuilt.groups, "\(order) \(indices)")
                XCTAssertEqual(incremental.filterHits, rebuilt.filterHits)
                XCTAssertEqual(incremental.extraBytes, rebuilt.extraBytes)
                XCTAssertEqual(incremental.extraCopyCount, rebuilt.extraCopyCount)
            }
            XCTAssertEqual(cache.buildCount, 1)
        }
    }
}

@MainActor private final class MatchReloadRecordingTable: NSTableView {
    private(set) var fullReloads = 0
    private(set) var updatedRows = IndexSet()

    override func reloadData() {
        fullReloads += 1
        super.reloadData()
    }

    override func reloadData(forRowIndexes rowIndexes: IndexSet, columnIndexes: IndexSet) {
        updatedRows.formUnion(rowIndexes)
        super.reloadData(forRowIndexes: rowIndexes, columnIndexes: columnIndexes)
    }
}
