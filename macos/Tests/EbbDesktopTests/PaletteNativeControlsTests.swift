import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PaletteNativeControlsTests: XCTestCase {
    func testToolbarSearchCarriesTheWorkspaceSchemeAcrossTheNativeBoundary() throws {
        for scheme in [ColorScheme.light, .dark] {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 40), styleMask: [.borderless], backing: .buffered, defer: false)
            // Reproduce the split: native toolbar/window appearance differs
            // from the explicit scheme inherited through SwiftUI.
            window.appearance = NSAppearance(named: scheme == .light ? .darkAqua : .aqua)
            let host = NSHostingView(rootView: NativeCommandSearch(store: EbbStore()).environment(\.colorScheme, scheme))
            window.contentView = host
            defer { window.contentView = nil }
            host.layoutSubtreeIfNeeded()
            let button = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? CommandSearchButton }.first)
            let coordinator = try XCTUnwrap(button.target as? CommandSearchCoordinator)
            XCTAssertEqual(coordinator.appearance?.bestMatch(from: [.aqua, .darkAqua]), scheme == .light ? .aqua : .darkAqua)
        }
    }

    func testSearchFieldHandlesNavigationAndCommitWithoutReplacingTextEditingKeys() {
        var events: [String] = []
        let input = PaletteSearchInput(text: .constant("thumbnail"), submit: { events.append("submit") },
            move: { events.append($0 > 0 ? "down" : "up") }, cancel: { events.append("cancel") })
        let coordinator = PaletteSearchInputCoordinator(input: input)
        let field = NSSearchField(), editor = NSTextView()
        for selector in [#selector(NSResponder.moveDown(_:)), #selector(NSResponder.moveUp(_:)),
                         #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.cancelOperation(_:))] {
            XCTAssertTrue(coordinator.control(field, textView: editor, doCommandBy: selector))
        }
        XCTAssertFalse(coordinator.control(field, textView: editor, doCommandBy: #selector(NSResponder.moveLeft(_:))))
        XCTAssertEqual(events, ["down", "up", "submit", "cancel"])
    }

    func testNativeSelectionSurvivesRowReorderingAndNeverCommitsAGroupHeading() throws {
        let coordinator = PaletteResultsCoordinator()
        let scroll = PaletteResultsList.makeScrollView(coordinator: coordinator)
        scroll.frame = CGRect(x: 0, y: 0, width: 640, height: 420)
        let first = PaletteCommand(id: "first", title: "First", symbol: "doc", destination: .help)
        let second = PaletteCommand(id: "second", title: "Second", symbol: "doc", destination: .help)
        var chosen: [String] = []
        coordinator.choose = { chosen.append($0) }
        coordinator.update([first, second], selectedID: second.id)
        let table = try XCTUnwrap(coordinator.table)
        XCTAssertFalse(coordinator.tableView(table, shouldSelectRow: 0))
        coordinator.update([second, first], selectedID: second.id)
        XCTAssertEqual(table.selectedRow, 1)
        coordinator.chooseSelected()
        XCTAssertEqual(chosen, [second.id])
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        coordinator.chooseSelected()
        XCTAssertEqual(chosen, [second.id])
    }

    func testRestoredSelectionBelowTheFoldIsRevealedOnFirstLayout() throws {
        let coordinator = PaletteResultsCoordinator()
        let scroll = PaletteResultsList.makeScrollView(coordinator: coordinator)
        let table = try XCTUnwrap(coordinator.table)
        let commands = (0..<24).map { index in
            PaletteCommand(id: "open-\(index)", title: "Item \(index)", symbol: "doc", destination: .help)
        }
        coordinator.update(commands, selectedID: commands[18].id)
        let frame = CGRect(x: 0, y: 0, width: 640, height: 420)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        defer { window.contentView = nil }
        window.contentView = scroll
        scroll.frame = frame
        window.layoutIfNeeded(); scroll.layoutSubtreeIfNeeded()

        XCTAssertEqual(table.selectedRow, 19)
        XCTAssertTrue(scroll.documentVisibleRect.intersects(table.rect(ofRow: 19)))
        var chosen: String?
        coordinator.choose = { chosen = $0 }
        coordinator.chooseSelected()
        XCTAssertEqual(chosen, commands[18].id)
    }

    func testReorderingKeepsTheSameSelectedResultVisible() throws {
        let coordinator = PaletteResultsCoordinator()
        let scroll = PaletteResultsList.makeScrollView(coordinator: coordinator)
        let table = try XCTUnwrap(coordinator.table)
        let frame = CGRect(x: 0, y: 0, width: 640, height: 420)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        defer { window.contentView = nil }
        window.contentView = scroll
        scroll.frame = frame
        window.layoutIfNeeded()
        let commands = (0..<20).map { index in
            PaletteCommand(id: "command-\(index)", title: "Action \(index)", symbol: "doc", destination: .help)
        }
        let selection = try XCTUnwrap(commands.first)
        coordinator.update(commands, selectedID: selection.id)
        scroll.layoutSubtreeIfNeeded()
        XCTAssertTrue(scroll.documentVisibleRect.contains(table.rect(ofRow: 1)))

        coordinator.update(Array(commands.dropFirst()) + [selection], selectedID: selection.id)
        scroll.layoutSubtreeIfNeeded()
        XCTAssertEqual(table.selectedRow, commands.count)
        XCTAssertTrue(scroll.documentVisibleRect.contains(table.rect(ofRow: table.selectedRow)))
        var opened: String?
        coordinator.choose = { opened = $0 }
        coordinator.chooseSelected()
        XCTAssertEqual(opened, selection.id)
    }

    func testRecreatingTheNativePaletteRetainsTheSearchField() throws {
        let store = EbbStore()
        store.paletteSearch.query = "Archive Studio"
        store.paletteSearch.scope = .files
        for _ in 0..<2 {
            let (host, window) = AppLibraryFixture.mount(EbbCommandPalette(store: store), size: CommandSearchPanel.contentSize)
            defer { window.contentView = nil }
            let field = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? PaletteSearchField }.first)
            XCTAssertEqual(field.stringValue, "Archive Studio")
            XCTAssertEqual(field.placeholderString, PaletteScope.files.placeholder)
        }
    }

    func testSameNamedFilesShowDifferentLocationsAndRetainTheExactPaths() throws {
        let coordinator = PaletteResultsCoordinator()
        let scroll = PaletteResultsList.makeScrollView(coordinator: coordinator)
        scroll.frame = CGRect(x: 0, y: 0, width: 640, height: 420)
        let root = "/scan"
        let title = "Archive final — Müşteri 東京 — delivery manifest with reference photos March 2026.pdf"
        let scan = Meta(id: "saved", time: "", root: root, scanned: 1, files: 2)
        let source = SavedScanSource(client: nil, scan: scan)
        let items = [2025, 2026].map { year in
            FileItem(path: "\(root)/Projects/International Editorial and Campaign Deliveries/Client delivery \(year)/\(title)",
                name: title, kind: "file", alloc: UInt64(year * 4096), bytes: 0, files: 1, modified: 1)
        }
        let commands = items.map { PaletteCommand.scannedFile($0, source: source) }
        coordinator.update(commands, selectedID: commands[0].id)
        let table = try XCTUnwrap(coordinator.table)
        for (index, item) in items.enumerated() {
            let cell = try XCTUnwrap(coordinator.tableView(table, viewFor: table.tableColumns.first, row: index + 1) as? PaletteResultCell)
            cell.setFrameSize(.init(width: 628, height: 56))
            cell.layoutSubtreeIfNeeded()
            XCTAssertEqual(cell.name.stringValue, title)
            XCTAssertTrue(cell.detail.stringValue.hasSuffix("Client delivery \(2025 + index)"))
            XCTAssertFalse(cell.detail.stringValue.contains(title))
            XCTAssertFalse(cell.detail.stringValue.hasPrefix(root))
            XCTAssertEqual(cell.toolTip, title + "\n" + item.path)
            XCTAssertEqual(cell.accessibilityHelp(), item.path)
            XCTAssertEqual(cell.size.stringValue, DiskFormat.bytes(item.alloc) + " on disk")
            XCTAssertLessThan(cell.detail.frame.maxX, cell.size.frame.minX)
            XCTAssertTrue(cell.bounds.contains(cell.name.frame))
            XCTAssertTrue(cell.bounds.contains(cell.size.frame))
        }
        coordinator.update([PaletteCommand(id: "task", title: "Task", symbol: "doc", hint: "Task options", destination: .help)], selectedID: "task")
        let task = try XCTUnwrap(coordinator.tableView(table, viewFor: table.tableColumns.first, row: 1) as? PaletteResultCell)
        XCTAssertTrue(task.size.isHidden)
        XCTAssertNil(task.accessibilityHelp())
    }

    func testCellKeepsItsTitleInsideTheRowAfterAnInitialResize() {
        let row = NSTableRowView(frame: NSRect(x: 0, y: 0, width: 640, height: 28))
        let cell = PaletteResultCell(frame: row.bounds)
        cell.name.stringValue = "Remove or reset an app"
        cell.detail.stringValue = "Choose an app and its related files"
        row.addSubview(cell)
        cell.needsLayout = true
        row.layoutSubtreeIfNeeded()
        row.setFrameSize(NSSize(width: 640, height: 56))
        row.layoutSubtreeIfNeeded()
        XCTAssertEqual(cell.bounds.height, row.bounds.height)
        XCTAssertTrue(cell.bounds.contains(cell.name.frame), "The primary title must not remain outside a resized cell")
    }

    func testToolbarPresenterDoesNotRetainTheWorkspaceAfterDismantling() {
        var store: EbbStore? = EbbStore()
        weak var released: EbbStore?
        released = store
        let coordinator = CommandSearchCoordinator(store: store!)
        coordinator.dismantle()
        store = nil
        XCTAssertNil(released)
    }

    func testSearchPanelStaysWithinTheScreenAndCentersOverTheWorkspace() {
        let size = CommandSearchPanel.contentSize
        let parent = NSRect(x: 0, y: 0, width: 1200, height: 800)
        let screen = NSRect(x: 0, y: 0, width: 1800, height: 1100)
        let origin = CommandSearchPanel.origin(size: size, parent: parent, screen: screen)
        XCTAssertEqual(origin.x + size.width / 2, parent.midX)
        XCTAssertTrue(parent.contains(NSRect(origin: origin, size: size)))
        let edge = CommandSearchPanel.origin(size: size, parent: parent.offsetBy(dx: 1500, dy: -500), screen: screen)
        XCTAssertTrue(screen.contains(NSRect(origin: edge, size: size)))
    }

    func testRemovingTheToolbarCancelsAQueuedUIAction() {
        let store = EbbStore()
        let coordinator = CommandSearchCoordinator(store: store)
        let window = NSWindow()
        store.commandSearchOwner = window
        coordinator.workspaceWindow = window
        store.showCommands = true
        store.choosePaletteCommand(.task(.apps))
        coordinator.dismantle()
        XCTAssertFalse(store.finishPaletteDismissal())
        XCTAssertEqual(store.section, .overview)
    }

    func testAnUnrelatedWindowCannotDropTheOtherWindowsQueuedCommand() {
        let store = EbbStore()
        let owner = NSWindow(), other = NSWindow()
        store.commandSearchOwner = owner
        store.showCommands = true
        store.choosePaletteCommand(.task(.apps))
        let unrelated = CommandSearchCoordinator(store: store)
        unrelated.workspaceWindow = other
        unrelated.dismantle()
        XCTAssertTrue(store.finishPaletteDismissal())
        XCTAssertEqual(store.section, .apps)
    }
}
