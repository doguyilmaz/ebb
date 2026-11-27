import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PaletteLayoutTests: XCTestCase {
    func testSelectionChangesKeepEveryVisibleTitleInsideItsCell() throws {
        let coordinator = PaletteResultsCoordinator()
        let scroll = PaletteResultsList.makeScrollView(coordinator: coordinator)
        let panel = CommandSearchPanel(contentRect: NSRect(x: 0, y: 0, width: 640, height: 420), styleMask: [.borderless], backing: .buffered, defer: false)
        panel.contentView = scroll
        scroll.frame = panel.contentLayoutRect
        defer { panel.contentView = nil }
        let commands = (0..<8).map { index in
            PaletteCommand(id: "task-\(index)", title: "Task \(index)", symbol: "doc", hint: "Details for task \(index)", destination: .help)
        }
        let table = try XCTUnwrap(coordinator.table)
        for selected in 0..<5 {
            coordinator.update(commands, selectedID: commands[selected].id)
            scroll.layoutSubtreeIfNeeded()
            table.layoutSubtreeIfNeeded()
            table.displayIfNeeded()
            for row in 1...6 {
                let cell = try XCTUnwrap(table.view(atColumn: 0, row: row, makeIfNecessary: true) as? PaletteResultCell)
                cell.layoutSubtreeIfNeeded()
                XCTAssertTrue(cell.bounds.contains(cell.name.frame), "Selection \(selected), row \(row): cell \(cell.bounds), name \(cell.name.frame)")
                XCTAssertFalse(cell.name.isHidden)
                XCTAssertEqual(cell.name.stringValue, commands[row - 1].title)
            }
        }
    }

    func testSearchContentAndListFitThePanel() throws {
        let size = CommandSearchPanel.contentSize
        let panel = CommandSearchPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        let host = NSHostingController(rootView: EbbCommandPalette(store: EbbStore()))
        panel.installContent(host, size: size)
        host.view.wantsLayer = true
        host.view.layer?.cornerRadius = 14
        host.view.layer?.masksToBounds = true
        defer { panel.contentViewController = nil }
        host.view.layoutSubtreeIfNeeded()
        let scroll = try XCTUnwrap(findScroll(in: host.view))
        scroll.layoutSubtreeIfNeeded()
        let table = try XCTUnwrap(scroll.documentView as? PaletteTableView)
        table.layoutSubtreeIfNeeded()
        print("palette layout: panel=\(panel.contentLayoutRect) host=\(host.view.frame) scroll=\(scroll.frame) visible=\(table.visibleRect)")
        XCTAssertEqual(host.view.bounds.height, size.height, accuracy: 1)
        XCTAssertEqual(scroll.frame.height, 420, accuracy: 1)
        XCTAssertLessThanOrEqual(scroll.convert(scroll.bounds, to: host.view).maxY, host.view.bounds.maxY + 1)
        XCTAssertTrue(table.visibleRect.contains(table.rect(ofRow: 5)), "The fifth result must be visible without scrolling")
    }

    func testQuickActionSearchMountsAnIndependentTaskSession() throws {
        let store = EbbStore()
        store.paletteSearch.scope = .files
        store.paletteSearch.query = "Harbor Report"
        store.paletteSearch.selectedID = "path:prior-file"

        QuickActionDestination.search(.apps).perform(in: store)
        let taskHost = NSHostingController(rootView: EbbCommandPalette(store: store))
        let size = CommandSearchPanel.contentSize
        let panel = CommandSearchPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        defer { panel.contentViewController = nil }
        panel.installContent(taskHost, size: size)
        taskHost.view.layoutSubtreeIfNeeded()
        let taskField = try XCTUnwrap(taskHost.view.paletteSearchField())
        let table = try XCTUnwrap(findScroll(in: taskHost.view)?.documentView as? PaletteTableView)
        let first = try XCTUnwrap(table.view(atColumn: 0, row: 1, makeIfNecessary: true) as? PaletteResultCell)
        XCTAssertEqual(first.name.stringValue, WorkspaceQuickAction.apps.title)
        XCTAssertEqual(taskField.placeholderString, PaletteScope.tasks.placeholder)
        XCTAssertTrue(taskField.stringValue.isEmpty)
        taskField.stringValue = "compare PDF"
        taskField.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: taskField))
        XCTAssertEqual(store.paletteSearch.query, "Harbor Report")
        XCTAssertEqual(store.paletteSearch.scope, .files)
        XCTAssertEqual(store.paletteSearch.selectedID, "path:prior-file")

        store.showCommands = false
        let generalHost = NSHostingController(rootView: EbbCommandPalette(store: store))
        panel.installContent(generalHost, size: size)
        generalHost.view.layoutSubtreeIfNeeded()
        let generalField = try XCTUnwrap(generalHost.view.paletteSearchField())
        XCTAssertEqual(generalField.stringValue, "Harbor Report")
        XCTAssertEqual(generalField.placeholderString, PaletteScope.files.placeholder)
    }

    private func findScroll(in view: NSView) -> NSScrollView? {
        if let scroll = view as? NSScrollView { return scroll }
        for child in view.subviews { if let scroll = findScroll(in: child) { return scroll } }
        return nil
    }

    func testScopesKeepTheSameFieldListAndPanelBoundsInBothAppearances() throws {
        for dark in [false, true] {
            let state = PaletteSearchState(), store = EbbStore()
            let size = CommandSearchPanel.contentSize
            let panel = CommandSearchPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            let host = NSHostingController(rootView: EbbCommandPalette(store: store, state: state).environment(\.colorScheme, dark ? .dark : .light))
            panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            panel.installContent(host, size: size)
            defer { panel.contentViewController = nil }
            host.view.layoutSubtreeIfNeeded()
            let field = try XCTUnwrap(SourcesFixture.views(host.view).compactMap { $0 as? PaletteSearchField }.first)
            let scroll = try XCTUnwrap(findScroll(in: host.view))
            let table = try XCTUnwrap(scroll.documentView as? PaletteTableView)
            let frame = scroll.convert(scroll.bounds, to: host.view)
            for scope in [PaletteScope.files, .tasks, .places, .all, .files] {
                state.scope = scope
                state.query = "cleanup"
                host.view.layoutSubtreeIfNeeded()
                XCTAssertEqual(panel.contentLayoutRect.size, size)
                XCTAssertEqual(host.view.bounds.size, size)
                XCTAssertTrue(findScroll(in: host.view) === scroll)
                XCTAssertTrue(scroll.documentView === table)
                XCTAssertTrue(SourcesFixture.views(host.view).contains { $0 === field })
                XCTAssertEqual(field.stringValue, "cleanup")
                XCTAssertEqual(field.placeholderString, scope.placeholder)
                XCTAssertEqual(scroll.convert(scroll.bounds, to: host.view), frame)
                XCTAssertTrue(host.view.bounds.contains(frame))
                let commands = PaletteCatalog.commands(in: store, disks: nil, query: state.query).filter { scope.includes($0.group) }
                XCTAssertEqual(table.numberOfRows, PaletteResultRow.rows(commands).count)
            }
        }
    }
}
