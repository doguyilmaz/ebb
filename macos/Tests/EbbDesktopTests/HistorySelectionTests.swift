import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class HistorySelectionTests: XCTestCase {
    func testDifferentScanRootsAreNeverConnectedOrCompared() {
        let all = [Meta(id: "b1", time: "2026-11-12T12:00:00Z", root: "/B", scanned: 900), Meta(id: "a2", time: "2026-11-12T11:00:00Z", root: "/A", scanned: 110), Meta(id: "a1", time: "2026-11-12T10:00:00Z", root: "/A", scanned: 100)]
        let state = HistoryState()
        state.reconcile(in: all, preferredRoot: "/A")
        XCTAssertEqual(state.snapshots(in: all).map(\.id), ["a2", "a1"])
        XCTAssertEqual(state.from, "a1")
        XCTAssertEqual(state.to, "a2")
        state.root = "/B"
        state.reconcile(in: all, preferredRoot: nil)
        XCTAssertEqual(state.to, "b1")
        XCTAssertEqual(state.from, "")
    }
}
