import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DashboardChangesTests: XCTestCase {
    func testOnlyBothMatchingScansSupplyDirectionAndFolders() throws {
        let store = try OverviewFixture.store()
        let scan = try XCTUnwrap(store.status?.last)
        let prior = Meta(id: "earlier", time: "2026-11-14T12:00:00Z", root: scan.root, scanned: 10_000_000_000)
        let diff = DiffResponse(from: prior, to: scan, changes: [
            Change(path: "/SampleDisk/Projects", before: 4_000_000_000, after: 7_000_000_000, delta: 3_000_000_000),
            Change(path: "/SampleDisk/Downloads", before: 3_000_000_000, after: 2_000_000_000, delta: -1_000_000_000),
            Change(path: "/SampleDisk2/Other", after: 5_000_000_000, delta: 5_000_000_000)
        ])
        let changes = DashboardChanges(snapshot: scan, previous: prior, comparison: diff)
        XCTAssertEqual(changes.largest?.path, "/SampleDisk/Projects")
        XCTAssertEqual(changes.smallest?.path, "/SampleDisk/Downloads")
        XCTAssertNil(DashboardChanges(snapshot: scan, previous: scan, comparison: diff).largest)
        XCTAssertNil(DashboardChanges(snapshot: prior, previous: prior, comparison: diff).smallest)
        store.history = [scan, prior]
        store.latestDiff = diff
        let (host, window) = AppLibraryFixture.mount(OverviewView(store: store)
            .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper).environment(\.colorScheme, .dark),
            appearance: NSAppearance(named: .darkAqua))
        defer { window.contentView = nil }
        XCTAssertFalse(AppLibraryFixture.views(host).contains { $0 is NSScrollView })
        try renderFixture(host, name: "dashboard-changes")
    }
}
