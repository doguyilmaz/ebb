import AppKit
import XCTest
@testable import EbbDesktop

@MainActor
final class NativeScrollRestorationTests: XCTestCase {
    private final class Table: NSTableView, NSTableViewDataSource {
        var forcedLayouts = 0

        override func layoutSubtreeIfNeeded() {
            forcedLayouts += 1
            super.layoutSubtreeIfNeeded()
        }

        func numberOfRows(in tableView: NSTableView) -> Int { 500 }
    }

    private func fixture(contentInsets: NSEdgeInsets = .init()) -> (NSWindow, NativeFileScrollView, Table) {
        let frame = NSRect(x: 0, y: 0, width: 440, height: 320)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        let scroll = NativeFileScrollView(frame: frame)
        scroll.hasVerticalScroller = true
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = contentInsets
        let table = Table(frame: frame)
        table.headerView = nil
        let column = NSTableColumn(identifier: .init("name"))
        column.width = 320
        table.addTableColumn(column)
        table.rowHeight = 24
        table.dataSource = table
        scroll.documentView = table
        window.contentView = scroll
        table.reloadData()
        window.layoutIfNeeded()
        scroll.layoutSubtreeIfNeeded()
        return (window, scroll, table)
    }

    func testAlreadyAtTopSettlesWithoutForcingAnotherTableLayout() {
        let (window, scroll, table) = fixture()
        defer { window.contentView = nil }
        var settled: CGFloat?
        scroll.didScroll = { settled = $0 }
        let before = table.forcedLayouts
        scroll.restore(to: 0)
        scroll.layout()
        XCTAssertEqual(table.forcedLayouts, before)
        XCTAssertEqual(scroll.contentView.bounds.origin, .zero)
        XCTAssertEqual(settled, 0)
        scroll.restore(to: 0, revealingRow: 150)
        scroll.layoutSubtreeIfNeeded()
        let row = table.rect(ofRow: 150)
        XCTAssertTrue(scroll.documentVisibleRect.contains(NSPoint(x: row.midX, y: row.midY)))
        scroll.restore(to: 0)
        scroll.layoutSubtreeIfNeeded()
        XCTAssertEqual(scroll.contentView.bounds.origin, .zero)
    }

    func testTopRestorationRespectsBrowseTableInsets() {
        let insets = NSEdgeInsets(top: 0, left: 10, bottom: 0, right: 18)
        let (window, scroll, table) = fixture(contentInsets: insets)
        defer { window.contentView = nil }
        scroll.restore(to: 0)
        scroll.layoutSubtreeIfNeeded()
        let origin = scroll.contentView.bounds.origin
        let before = table.forcedLayouts
        scroll.restore(to: 0)
        scroll.layout()
        XCTAssertEqual(scroll.contentView.bounds.origin, origin)
        XCTAssertEqual(scroll.retainedPosition, 0)
        XCTAssertEqual(table.forcedLayouts, before)
    }

    func testWheelInputSupersedesPendingRestoration() async throws {
        let (window, scroll, _) = fixture()
        defer { window.contentView = nil }
        scroll.restore(to: 400)
        scroll.layoutSubtreeIfNeeded()
        XCTAssertEqual(scroll.contentView.bounds.minY, 400, accuracy: 0.5)
        let wheel = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel,
                                          wheelCount: 1, wheel1: -32, wheel2: 0, wheel3: 0))
        let event = try XCTUnwrap(NSEvent(cgEvent: wheel))
        scroll.restore(to: 2000)
        scroll.scrollWheel(with: event)
        scroll.layoutSubtreeIfNeeded()
        // AppKit can apply a mouse-wheel delta on a later run-loop iteration.
        let deadline = ContinuousClock.now + .seconds(1)
        while scroll.contentView.bounds.minY == 400, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertGreaterThan(scroll.contentView.bounds.minY, 400)
        XCTAssertLessThan(scroll.contentView.bounds.minY, 1000)
        XCTAssertEqual(scroll.retainedPosition, scroll.contentView.bounds.minY)
    }

    func testMomentumDoesNotCancelANewRowReveal() throws {
        let (window, scroll, table) = fixture()
        defer { window.contentView = nil }
        let wheel = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel,
                                          wheelCount: 1, wheel1: -8, wheel2: 0, wheel3: 0))
        wheel.setIntegerValueField(.scrollWheelEventMomentumPhase, value: Int64(CGMomentumScrollPhase.continuous.rawValue))
        let event = try XCTUnwrap(NSEvent(cgEvent: wheel))
        XCTAssertFalse(event.momentumPhase.isEmpty)
        scroll.restore(to: 0, revealingRow: 350)
        scroll.scrollWheel(with: event)
        scroll.layoutSubtreeIfNeeded()
        let row = table.rect(ofRow: 350)
        XCTAssertTrue(scroll.documentVisibleRect.contains(NSPoint(x: row.midX, y: row.midY)))
    }
}
