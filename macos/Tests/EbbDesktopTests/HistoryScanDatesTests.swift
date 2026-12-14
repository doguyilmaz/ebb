import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class HistoryScanDatesTests: XCTestCase {
    func testSameMinuteAndShortChartRangesKeepSecondsAndNearestScan() throws {
        let first = Meta(id: "a", time: "2026-11-12T10:00:05Z", root: "/SampleDisk")
        let second = Meta(id: "b", time: "2026-11-12T10:00:58Z", root: first.root)
        let third = Meta(id: "c", time: "2026-11-12T10:02:03Z", root: first.root)
        let menu = HistoryScanDates([second, first])
        XCTAssertTrue(menu.showSeconds)
        XCTAssertNotEqual(menu.entries[0].label, menu.entries[1].label)
        XCTAssertFalse(HistoryScanDates([first, third]).showSeconds)
        let chart = HistoryScanDates([third, first, second], chart: true)
        XCTAssertEqual(chart.span, 118)
        XCTAssertTrue(chart.showSeconds)
        let date = try XCTUnwrap(chart.entries[1].date)
        XCTAssertEqual(chart.nearest(to: date.addingTimeInterval(40)), second)
        let missing = HistoryScanDates([Meta(id: "d", time: "unknown", root: first.root)])
        XCTAssertNil(missing.nearest(to: date))
        XCTAssertEqual(missing.entries.first?.label, "unknown")
    }

    func testScanChoicesKeepDistinctIDsEvenWhenTheirTitlesMatch() throws {
        let snapshots = ["one", "two", "three"].map { Meta(id: $0, time: "2026-11-10T10:00:00Z", root: "/SampleDisk") }
        let store = EbbStore()
        store.history = snapshots
        let state = store.historyState
        state.reconcile(in: snapshots, preferred: nil)
        let (host, window) = AppLibraryFixture.mount(HistoryWorkspacePanel(store: store, state: state))
        defer { window.contentView = nil }
        let menus = AppLibraryFixture.views(host).compactMap { $0 as? NSPopUpButton }
        let from = try XCTUnwrap(menus.first { $0.accessibilityLabel() == "From" })
        let to = try XCTUnwrap(menus.first { $0.accessibilityLabel() == "To" })
        XCTAssertEqual(from.itemArray.compactMap { $0.representedObject as? String }, ["two", "three"])
        XCTAssertEqual(from.itemTitles.first, from.itemTitles.last)
        from.selectItem(at: 1)
        XCTAssertTrue(from.sendAction(from.action, to: from.target))
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(state.from, "three")
        XCTAssertEqual(state.to, "one")
        XCTAssertEqual(to.itemArray.compactMap { $0.representedObject as? String }, ["one", "two"])
    }

    func testLongHistoryKeepsFullMenusAndDisplaysTheSelectedDates() throws {
        let store = EbbStore()
        let formatter = ISO8601DateFormatter()
        store.history = (0..<100).map { index in
            let time = Date(timeIntervalSince1970: 1_777_777_777 - Double(index) * 3300)
            return Meta(id: String(index), time: formatter.string(from: time), root: "/SampleDisk")
        }
        let state = store.historyState
        state.reconcile(in: store.history, preferred: nil)
        let (host, window) = AppLibraryFixture.mount(HistoryWorkspacePanel(store: store, state: state))
        defer { window.contentView = nil }
        let menus = AppLibraryFixture.views(host).compactMap { $0 as? NSPopUpButton }
        let from = try XCTUnwrap(menus.first { $0.accessibilityLabel() == "From" })
        let to = try XCTUnwrap(menus.first { $0.accessibilityLabel() == "To" })
        for menu in [from, to] {
            XCTAssertEqual(menu.numberOfItems, 99)
            XCTAssertTrue((150...260).contains(menu.bounds.width))
            XCTAssertGreaterThan(menu.bounds.height, 18)
            XCTAssertEqual(menu.title, menu.selectedItem?.title)
        }
        let last = try XCTUnwrap(from.lastItem)
        let id = try XCTUnwrap(last.representedObject as? String)
        from.select(last)
        XCTAssertTrue(from.sendAction(from.action, to: from.target))
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(state.from, id)
        XCTAssertEqual(from.title, last.title)
        XCTAssertFalse(to.itemArray.contains { $0.representedObject as? String == id })
    }

    func testSourceLabelsDisambiguateSameNamesAndReplacedDisks() {
        let current = Meta(id: "3", time: "2026-11-12T10:00:05Z", root: "/A/Archive", rootIdentity: "new")
        let older = Meta(id: "2", time: "2026-11-11T10:00:05Z", root: current.root, rootIdentity: "new")
        let legacy = Meta(id: "1", time: "2026-11-10T10:00:05Z", root: current.root)
        let other = Meta(id: "4", time: "", root: "/B/Archive")
        let options = HistoryScanSource.options(in: [other, current, older, legacy])
        XCTAssertEqual(options.map(\.label), [current.root + " · " + DiskFormat.dateWithSeconds(current.time),
            legacy.root + " · identity not recorded", other.root])
    }
}
