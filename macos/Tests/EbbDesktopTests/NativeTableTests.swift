import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class NativeTableTests: XCTestCase {
    func testRowCheckboxKeepsNativeStatesAndAccessibility() throws {
        let frame = CGRect(x: 0, y: 0, width: 48, height: 48)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        let host = NSView(frame: frame)
        window.contentView = host
        let checkbox = NativeFileCell().check
        let reference = TideBezelButton(checkboxWithTitle: "", target: nil, action: nil)
        reference.controlSize = .small
        for button in [checkbox, AppFileNameCell().check, CleanupNameCell().check] {
            XCTAssertEqual(button.accessibilityRole(), reference.accessibilityRole())
            XCTAssertEqual(button.acceptsFirstResponder, reference.acceptsFirstResponder)
            XCTAssertEqual(button.intrinsicContentSize, reference.intrinsicContentSize)
        }

        func image(_ button: NSButton, state: NSControl.StateValue, enabled: Bool) throws -> Data {
            button.frame = CGRect(x: 15, y: 15, width: 18, height: 18)
            button.allowsMixedState = true
            button.isEnabled = enabled
            button.state = state
            host.addSubview(button)
            defer { button.removeFromSuperview() }
            window.layoutIfNeeded()
            return try RenderedViewPixels.bytes(in: host, region: host.bounds)
        }

        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            window.appearance = NSAppearance(named: appearance)
            for enabled in [true, false] {
                var states = Set<Data>()
                for state in [NSControl.StateValue.off, .on, .mixed] {
                    let expected = try image(reference, state: state, enabled: enabled)
                    XCTAssertEqual(try image(checkbox, state: state, enabled: enabled), expected)
                    states.insert(expected)
                }
                XCTAssertEqual(states.count, 3)
            }
        }
    }

    private func item(_ name: String, size: UInt64) -> FileItem { FileItem(path: "/scan/" + name, name: name, kind: "file", alloc: size, bytes: size, files: 1, modified: 1) }

    private func scrollFixture(state: ExploreState, selection: Binding<FilePathSet> = .constant([])) throws -> (NativeFileTableContainer, NativeFileTableCoordinator, NativeFileTableView) {
        let coordinator = NativeFileTableCoordinator(state: state, selection: selection)
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        return (container, coordinator, try XCTUnwrap(coordinator.table))
    }

    func testRestoresTheSavedPositionAfterTheNewTableReceivesItsWindowSize() throws {
        let state = ExploreState()
        state.tablePositions[.init(path: "/scan|list")] = 1200
        let (container, coordinator, table) = try scrollFixture(state: state)
        coordinator.update(items: (0..<200).map { item("item-\($0)", size: UInt64($0)) }, key: "/scan|list")
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = container
        defer { window.contentView = nil }
        window.layoutIfNeeded()
        container.layoutSubtreeIfNeeded()
        table.layoutSubtreeIfNeeded()
        XCTAssertEqual(container.scroll.contentView.bounds.minY, 1200, accuracy: 1)
        XCTAssertEqual(state.tablePositions[.init(path: "/scan|list")] ?? -1, 1200, accuracy: 1)
    }

    func testReturningFromAShortFolderPreservesTheLongFoldersScrollPosition() throws {
        let state = ExploreState()
        let (container, coordinator, table) = try scrollFixture(state: state)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = container
        defer { window.contentView = nil }
        let long = (0..<200).map { item("item-\($0)", size: UInt64($0)) }
        coordinator.update(items: long, key: "/scan/long|list")
        window.layoutIfNeeded()
        container.layoutSubtreeIfNeeded()
        table.layoutSubtreeIfNeeded()
        table.scrollRowToVisible(80)
        container.scroll.reflectScrolledClipView(container.scroll.contentView)
        let before = container.scroll.contentView.bounds.minY
        XCTAssertGreaterThan(before, 500)
        coordinator.update(items: [item("short", size: 1)], key: "/scan/short|list")
        container.layoutSubtreeIfNeeded()
        coordinator.update(items: long, key: "/scan/long|list")
        container.layoutSubtreeIfNeeded()
        table.layoutSubtreeIfNeeded()
        XCTAssertEqual(container.scroll.contentView.bounds.minY, before, accuracy: 1)
        XCTAssertEqual(state.tablePositions[.init(path: "/scan/long|list")] ?? -1, before, accuracy: 1)
    }

    func testConsecutiveUpdatesBeforeLayoutKeepThePendingRestoration() throws {
        let state = ExploreState()
        state.tablePositions[.init(path: "/scan|list")] = 1200
        let (container, coordinator, table) = try scrollFixture(state: state)
        let items = (0..<200).map { item("item-\($0)", size: UInt64($0)) }
        coordinator.update(items: Array(items.dropLast()), key: "/scan|list")
        coordinator.update(items: items, key: "/scan|list")
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = container
        defer { window.contentView = nil }
        window.layoutIfNeeded()
        container.layoutSubtreeIfNeeded()
        table.layoutSubtreeIfNeeded()
        XCTAssertEqual(container.scroll.contentView.bounds.minY, 1200, accuracy: 1)
        XCTAssertEqual(state.tablePositions[.init(path: "/scan|list")] ?? -1, 1200, accuracy: 1)
    }

    func testSameFilterRestoresItsOwnPositionWhenReopeningTheTable() throws {
        let state = ExploreState()
        let folder = "/scan"
        let key = folder + "|list"
        let items = (0..<150).map { item("Report-\($0)", size: UInt64($0)) }
        let (container, coordinator, table) = try scrollFixture(state: state)
        coordinator.basePath = folder
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 900, height: 600),
                              styleMask: [.titled], backing: .buffered, defer: false)
        defer { window.contentView = nil }
        window.contentView = container
        coordinator.update(items: items, key: key)
        container.layoutSubtreeIfNeeded()
        table.scrollRowToVisible(85)
        container.scroll.reflectScrolledClipView(container.scroll.contentView)
        let unfiltered = container.scroll.contentView.bounds.minY
        XCTAssertGreaterThan(unfiltered, 500)

        state.setFileFilter("Report", at: folder)
        coordinator.update(items: items, key: key, filter: state.fileFilter(at: folder))
        container.layoutSubtreeIfNeeded()
        XCTAssertEqual(container.scroll.contentView.bounds.minY, 0, accuracy: 1)
        table.scrollRowToVisible(35)
        container.scroll.reflectScrolledClipView(container.scroll.contentView)
        let filtered = container.scroll.contentView.bounds.minY
        XCTAssertGreaterThan(filtered, 500)
        XCTAssertLessThan(filtered, unfiltered)

        coordinator.close()
        let (reopened, restored, _) = try scrollFixture(state: state)
        restored.basePath = folder
        window.contentView = reopened
        restored.update(items: items, key: key, filter: state.fileFilter(at: folder))
        reopened.layoutSubtreeIfNeeded()
        XCTAssertEqual(reopened.scroll.contentView.bounds.minY, filtered, accuracy: 1)
        state.setFileFilter("", at: folder)
        restored.update(items: items, key: key, filter: state.fileFilter(at: folder))
        reopened.layoutSubtreeIfNeeded()
        XCTAssertEqual(reopened.scroll.contentView.bounds.minY, unfiltered, accuracy: 1)
    }

    func testParentReturnRevealsTheDepartedFolderAndPreservesCleanupSelection() throws {
        let state = ExploreState()
        var selected: FilePathSet = ["/other/keep"]
        let (container, coordinator, table) = try scrollFixture(state: state, selection: Binding(get: { selected }, set: { selected = $0 }))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = container
        defer { window.contentView = nil }
        let client = NSObject()
        func query(_ path: String, scan: String = "saved", revision: Int = 0, source: DirectoryQuery.Source = .scanned) -> DirectoryQuery {
            DirectoryQuery(path: path, scanID: scan, revision: revision, client: ObjectIdentifier(client), source: source)
        }
        let folder = FileItem(path: "/scan/child", name: "child", kind: "dir", alloc: 39, bytes: 39, files: 1, modified: 1)
        let siblings = (0..<100).map { item("item-\($0)", size: UInt64($0)) }
        let child = query(folder.path)
        let parent = query("/scan")
        coordinator.update(items: siblings + [folder], key: "/scan|list", directory: parent)
        window.layoutIfNeeded()
        container.layoutSubtreeIfNeeded()
        coordinator.update(items: [], key: "/scan/child|list", directory: child)
        container.layoutSubtreeIfNeeded()

        coordinator.update(items: siblings + [folder], key: "/scan|list", directory: parent)
        coordinator.update(items: Array(siblings.dropLast(3)) + [folder], key: "/scan|list", directory: parent)
        container.layoutSubtreeIfNeeded()
        let departedRow = table.selectedRow
        XCTAssertGreaterThan(departedRow, 0)
        let row = table.rect(ofRow: departedRow)
        let viewport = container.scroll.contentView.bounds
        XCTAssertEqual(viewport.maxY, row.maxY, accuracy: 1)
        XCTAssertLessThanOrEqual(viewport.minY, row.minY)
        XCTAssertEqual(selected, ["/other/keep"])
        var opened: String?
        coordinator.open = { opened = $0 }
        let enter = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
        XCTAssertTrue(coordinator.handleKey(enter))
        XCTAssertEqual(opened, folder.path)

        for changed in [query("/scan", scan: "replacement"), query("/scan", revision: 1),
                        query("/scan", source: .live(filter: "", limit: 2000))] {
            coordinator.update(items: [], key: "/scan/child|list", directory: child)
            container.layoutSubtreeIfNeeded()
            coordinator.update(items: siblings + [folder], key: "/scan|list", directory: changed)
            container.layoutSubtreeIfNeeded()
            XCTAssertEqual(table.selectedRow, -1)
            XCTAssertEqual(container.scroll.contentView.bounds.minY, viewport.minY, accuracy: 1)
            XCTAssertEqual(selected, ["/other/keep"])
        }
    }

    func testShortenedDataClampsThePositionWithoutDroppingCleanupSelections() throws {
        let state = ExploreState()
        var selected: FilePathSet = ["/scan/item-199", "/another-folder/keep"]
        let (container, coordinator, table) = try scrollFixture(state: state, selection: Binding(get: { selected }, set: { selected = $0 }))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = container
        defer { window.contentView = nil }
        coordinator.update(items: (0..<200).map { item("item-\($0)", size: UInt64($0)) }, key: "/scan|list")
        window.layoutIfNeeded()
        container.layoutSubtreeIfNeeded()
        table.scrollRowToVisible(80)
        container.scroll.reflectScrolledClipView(container.scroll.contentView)
        coordinator.update(items: [item("new", size: 1)], key: "/scan|list")
        container.layoutSubtreeIfNeeded()
        table.layoutSubtreeIfNeeded()
        XCTAssertEqual(container.scroll.contentView.bounds.minY, 0, accuracy: 1)
        XCTAssertEqual(selected, ["/scan/item-199", "/another-folder/keep"])
    }

    func testFirstRowRemainsBelowTheCustomHeader() {
        let container = NativeFileTableContainer(frame: CGRect(x: 0, y: 0, width: 900, height: 600))
        let table = NativeFileTableView()
        table.headerView = nil
        table.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name")))
        container.scroll.automaticallyAdjustsContentInsets = false
        container.scroll.documentView = table
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: .constant([]))
        table.dataSource = coordinator
        table.delegate = coordinator
        coordinator.table = table
        coordinator.update(items: [item("first", size: 100)], key: "/scan")
        container.layoutSubtreeIfNeeded()
        let firstRow = table.convert(table.rect(ofRow: 0), to: container)
        XCTAssertGreaterThanOrEqual(firstRow.minY, container.header.frame.maxY)
    }

    func testRowHighlightDoesNotChangeCleanupSelections() {
        var selected: FilePathSet = ["/another-folder/keep"]
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: Binding(get: { selected }, set: { selected = $0 }))
        let table = NativeFileTableView()
        table.allowsMultipleSelection = true
        table.dataSource = coordinator
        table.delegate = coordinator
        coordinator.table = table
        coordinator.update(items: [item("small", size: 1), item("large", size: 100)], key: "/scan")
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        coordinator.tableViewSelectionDidChange(Notification(name: NSTableView.selectionDidChangeNotification))
        XCTAssertEqual(selected, ["/another-folder/keep"])
    }

    func testSortingKeepsSelectedPathsAndVirtualDataSourceHandlesLargeLists() async {
        var selected: FilePathSet = ["/scan/item-9"]
        let state = ExploreState()
        let coordinator = NativeFileTableCoordinator(state: state, selection: Binding(get: { selected }, set: { selected = $0 }))
        let table = NativeFileTableView()
        table.allowsMultipleSelection = true
        table.dataSource = coordinator
        table.delegate = coordinator
        coordinator.table = table
        let items = (0..<2000).map { item("item-\($0)", size: UInt64($0)) }
        coordinator.update(items: items, key: "/scan")
        XCTAssertEqual(coordinator.numberOfRows(in: table), 2000)
        XCTAssertTrue(table.selectedRowIndexes.isEmpty)
        table.selectRowIndexes(IndexSet(integer: 1990), byExtendingSelection: false)
        coordinator.tableViewSelectionDidChange(Notification(name: NSTableView.selectionDidChangeNotification))
        let before = table.selectedRowIndexes
        XCTAssertEqual(before, IndexSet(integer: 1990))
        coordinator.tableView(table, didClick: NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name")))
        await coordinator.pendingSort?.value
        XCTAssertEqual(selected, ["/scan/item-9"])
        XCTAssertNotEqual(table.selectedRowIndexes, before)
        XCTAssertTrue(state.tableSortAscending)
    }

    func testNameSortStartedInsideASearchKeepsHighlightsAndCurrentProtectionWhenBroadening() async throws {
        let state = ExploreState()
        let query = LargeFilesQuery(path: "/scan", scanID: "saved", revision: 0, client: ObjectIdentifier(self),
                                    minimumBytes: 1 << 20, olderThanDays: 0)
        var files = (0..<600).reversed().map { item(($0.isMultiple(of: 2) ? "Clip " : "Draft ") + String($0), size: UInt64($0)) }
        let checked = "/scan/Draft 7"
        var picked: FilePathSet = [checked]
        let (container, coordinator, table) = try scrollFixture(state: state, selection: Binding(get: { picked }, set: { picked = $0 }))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1000, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = container
        defer { coordinator.close(); window.contentView = nil }
        let nameColumn = try XCTUnwrap(table.tableColumn(withIdentifier: .init("name")))
        func show(_ queryText: String) throws {
            state.setFileFilter(queryText, at: query.path)
            let visible = try XCTUnwrap(state.visibleLargeFiles(for: query))
            coordinator.update(items: visible, key: "/scan|files", filter: queryText)
        }
        func cell(_ row: Int) throws -> NativeFileCell {
            try XCTUnwrap(coordinator.tableView(table, viewFor: nameColumn, row: row) as? NativeFileCell)
        }
        state.largeFiles = .ready(query, files)
        try show("clip")
        table.selectRowIndexes(IndexSet(integer: 299), byExtendingSelection: false)
        coordinator.tableViewSelectionDidChange(Notification(name: NSTableView.selectionDidChangeNotification))
        coordinator.tableView(table, didClick: nameColumn)
        await coordinator.pendingSort?.value
        XCTAssertEqual(table.numberOfRows, 300)
        XCTAssertEqual(table.selectedRow, 0)
        XCTAssertEqual(try cell(0).check.filePath, "/scan/Clip 0")
        XCTAssertTrue(try XCTUnwrap(state.cachedFileRows).hasSource(files))
        try show("")
        XCTAssertEqual(table.numberOfRows, 600)
        XCTAssertEqual(table.selectedRow, 0)
        XCTAssertEqual(try cell(table.selectedRow).check.filePath, "/scan/Clip 0")
        XCTAssertEqual(picked, [checked])

        let replacement = FileItem(path: "/scan/Clip 0", name: "Clip 0", kind: "file", alloc: 0, bytes: 0,
                                   files: 1, modified: 2, readOnlyVolume: true)
        files[files.count - 1] = replacement
        state.largeFiles = .ready(query, files)
        try show("Clip 0")
        XCTAssertEqual(table.numberOfRows, 1)
        XCTAssertFalse(try cell(0).check.isEnabled)
        XCTAssertFalse(try cell(0).protectedMark.isHidden)
        XCTAssertEqual(picked, [checked])
    }

    func testRetiredNameSortCannotReplaceANewFolderOrRepopulateAClosedTable() async throws {
        let state = ExploreState()
        let (container, coordinator, table) = try scrollFixture(state: state)
        defer { container.scroll.documentView = nil }
        let name = try XCTUnwrap(table.tableColumn(withIdentifier: .init("name")))
        let large = (0..<2000).map { item("file-\($0)", size: UInt64(2000 - $0)) }
        coordinator.update(items: large, key: "/first")
        coordinator.tableView(table, didClick: name)
        let firstSort = try XCTUnwrap(coordinator.pendingSort)
        coordinator.update(items: [item("second", size: 17)], key: "/second")
        await firstSort.value
        XCTAssertTrue(firstSort.isCancelled)
        XCTAssertEqual(state.cachedFileRows?.first?.name, "second")
        XCTAssertEqual(table.numberOfRows, 1)

        coordinator.update(items: large, key: "/first")
        coordinator.tableView(table, didClick: name)
        let lastSort = try XCTUnwrap(coordinator.pendingSort)
        coordinator.close()
        state.reset()
        await lastSort.value
        XCTAssertTrue(lastSort.isCancelled)
        XCTAssertNil(state.cachedFileRows)
        XCTAssertEqual(coordinator.numberOfRows(in: table), 0)
    }

    func testReplacingCanonicallyEquivalentFilenamesUsesTheIncomingFilesystemSpelling() throws {
        let state = ExploreState()
        let (container, coordinator, table) = try scrollFixture(state: state)
        let column = try XCTUnwrap(table.tableColumns.first)
        for name in ["caf\u{e9}.txt", "cafe\u{301}.txt"] {
            let file = item(name, size: 17)
            coordinator.update(items: [file], key: "/scan")
            let cell = try XCTUnwrap(coordinator.tableView(table, viewFor: column, row: 0) as? NativeFileCell)
            XCTAssertEqual(Array(cell.check.filePath.utf8), Array(file.path.utf8))
            XCTAssertEqual(Array(try XCTUnwrap(state.cachedFileRows?.first).path.utf8), Array(file.path.utf8))
        }
        coordinator.close()
        container.scroll.documentView = nil
    }

    func testHidingTheFileCountColumnFallsBackToSizeWithoutChangingSelectedPaths() {
        let state = ExploreState()
        state.tableSortColumn = "files"
        let selected: FilePathSet = ["/scan/A large"]
        let coordinator = NativeFileTableCoordinator(state: state, selection: .constant(selected))
        let table = NativeFileTableView()
        let files = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("files"))
        table.addTableColumn(files)
        table.dataSource = coordinator
        table.delegate = coordinator
        coordinator.table = table
        let items = [
            FileItem(path: "/scan/A large", name: "A large", kind: "dir", alloc: 100, bytes: 100, files: 1, modified: 1),
            FileItem(path: "/scan/Z many", name: "Z many", kind: "dir", alloc: 1, bytes: 1, files: 100, modified: 1),
        ]
        coordinator.update(items: items, key: "/scan")
        XCTAssertEqual(table.selectedRow, -1)
        table.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        coordinator.tableViewSelectionDidChange(Notification(name: NSTableView.selectionDidChangeNotification))
        XCTAssertEqual(table.selectedRow, 1)
        files.isHidden = true
        coordinator.update(items: items, key: "/scan")
        XCTAssertEqual(state.tableSortColumn, "size")
        XCTAssertFalse(state.tableSortAscending)
        XCTAssertEqual(table.selectedRow, 0)
        XCTAssertEqual(selected, ["/scan/A large"])
    }

    func testSteadyLargeTableUpdatesRetainAccessibilityFocusAndHighlight() throws {
        let state = ExploreState()
        let (container, coordinator, table) = try scrollFixture(state: state)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1120, height: 620),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = container
        defer { window.contentView = nil }
        let items = (0..<5000).map { item("item-\($0).pdf", size: UInt64($0)) }
        let context = "/scan|list"
        coordinator.update(items: items, key: context)
        window.layoutIfNeeded()
        container.layoutSubtreeIfNeeded()
        table.selectRowIndexes(IndexSet(integer: 4), byExtendingSelection: false)
        coordinator.tableViewSelectionDidChange(Notification(name: NSTableView.selectionDidChangeNotification))
        func sizeHeader() throws -> DiskMapAccessibilityElement {
            try XCTUnwrap(container.header.accessibilityChildren()?.compactMap { $0 as? DiskMapAccessibilityElement }
                .first(where: { $0.accessibilityLabel() == "Sort by Size" }))
        }
        let originalHeader = try sizeHeader()
        let iterations = 100
        let samples = (0..<7).map { _ in
            let start = ProcessInfo.processInfo.systemUptime
            for _ in 0..<iterations {
                coordinator.update(items: items, key: context)
                container.layoutSubtreeIfNeeded()
            }
            return (ProcessInfo.processInfo.systemUptime - start) * 1_000_000 / Double(iterations)
        }.sorted()
        print("Native file table steady updates: \(items.count) rows, \(samples[samples.count / 2]) µs median per update")
        XCTAssertTrue(try sizeHeader() === originalHeader)
        XCTAssertEqual(table.selectedRowIndexes, IndexSet(integer: 4))
        let size = try XCTUnwrap(table.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("size")))
        coordinator.tableView(table, didClick: size)
        container.layoutSubtreeIfNeeded()
        XCTAssertTrue(try sizeHeader() === originalHeader)
        XCTAssertEqual(originalHeader.accessibilityValue() as? String, "Ascending")
        XCTAssertEqual(table.selectedRowIndexes, IndexSet(integer: items.count - 5))
        coordinator.setInteractive(false)
        container.layoutSubtreeIfNeeded()
        XCTAssertFalse(originalHeader.isAccessibilityEnabled())
        coordinator.close()
        XCTAssertNil(originalHeader.accessibilityParent())
        XCTAssertTrue(container.header.accessibilityChildren()?.isEmpty ?? true)
    }

    func testRecordedRowRetainsDetailsAndCanOnlyBeRemovedFromSelection() throws {
        var picked: FilePathSet = []
        let (container, coordinator, table) = try scrollFixture(state: ExploreState(),
            selection: Binding(get: { picked }, set: { picked = $0 }))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1120, height: 620),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = container
        defer { window.contentView = nil }
        for (issue, label) in [("missing", "No longer here"), ("changed", "Changed since scan"), ("unreadable", "Couldn’t verify item")] {
            let item = FileItem(path: "/scan/Work", name: "Work", kind: "dir", alloc: 8192, bytes: 0,
                                files: 4, modified: 1, recordedIssue: issue)
            let other = self.item("A local file", size: 128)
            let rows = FileTableRows([item, other])
            XCTAssertEqual(rows[0].path, other.path)
            XCTAssertEqual(rows.listedBytes, 128)
            XCTAssertTrue(rows.protectedPaths.contains(item.path))
            XCTAssertEqual(PathDetailTarget(item: item).recordedItem, item)
            picked = []
            coordinator.update(items: [item], key: "/scan|list")
            window.layoutIfNeeded()
            container.layoutSubtreeIfNeeded()
            let cell = try XCTUnwrap(table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? NativeFileCell)
            let finder = try XCTUnwrap(table.view(atColumn: table.numberOfColumns - 1, row: 0, makeIfNecessary: true) as? NativeFileActionButton)
            XCTAssertTrue(cell.detail.stringValue.contains(label))
            XCTAssertTrue(cell.check.isHidden)
            XCTAssertFalse(finder.isEnabled)
            picked = [item.path]
            coordinator.update(items: [item], key: "/scan|list")
            XCTAssertTrue(cell.check.isEnabled)
            cell.check.performClick(nil)
            XCTAssertTrue(picked.isEmpty)
        }
    }

    func testReusedRowsUpdateCleanupAndFinderWhenOnlyTheActionPolicyChanges() throws {
        let state = ExploreState()
        var picked: FilePathSet = []
        var live = true
        let (container, coordinator, table) = try scrollFixture(state: state,
            selection: Binding(get: { picked }, set: { picked = $0 }))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1120, height: 620),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = container
        defer { window.contentView = nil }
        coordinator.allowsLiveFileActions = { live }
        let file = item("report.pdf", size: 400)
        coordinator.update(items: [file], key: "/scan|list")
        window.layoutIfNeeded()
        container.layoutSubtreeIfNeeded()
        let cell = try XCTUnwrap(table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? NativeFileCell)
        let finder = try XCTUnwrap(table.view(atColumn: table.numberOfColumns - 1, row: 0, makeIfNecessary: true) as? NativeFileActionButton)
        XCTAssertTrue(cell.check.isEnabled)
        XCTAssertTrue(finder.isEnabled)

        live = false
        coordinator.update(items: [file], key: "/scan|list")
        XCTAssertFalse(cell.check.isEnabled)
        XCTAssertFalse(finder.isEnabled)

        picked = [file.path]
        coordinator.update(items: [file], key: "/scan|list")
        XCTAssertEqual(cell.check.state, .on)
        XCTAssertTrue(cell.check.isEnabled, "An existing cleanup selection can still be removed")
        XCTAssertFalse(finder.isEnabled)
        coordinator.setInteractive(false)
        XCTAssertFalse(cell.check.isEnabled)
    }

    func testChangingTheLocationCaptionRefreshesRowsInTheSameContext() throws {
        let (container, coordinator, table) = try scrollFixture(state: ExploreState())
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1120, height: 620),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = container
        defer { window.contentView = nil }
        let file = FileItem(path: "/scan/Work/report.pdf", name: "report.pdf", kind: "file",
                            alloc: 400, bytes: 400, files: 1, modified: 1)
        func caption() throws -> String {
            try XCTUnwrap(table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? NativeFileCell).detail.stringValue
        }
        coordinator.basePath = "/scan"
        coordinator.update(items: [file], key: "list")
        window.layoutIfNeeded()
        container.layoutSubtreeIfNeeded()
        XCTAssertEqual(try caption(), "Work")
        coordinator.basePath = "/other"
        coordinator.update(items: [file], key: "list")
        container.layoutSubtreeIfNeeded()
        XCTAssertEqual(try caption(), "/scan/Work")
    }
}
