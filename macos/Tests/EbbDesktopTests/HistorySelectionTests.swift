import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class HistorySelectionTests: XCTestCase {
    func testDifferentScanRootsAreNeverConnectedOrCompared() {
        let all = [Meta(id: "b1", time: "2026-11-12T12:00:00Z", root: "/B", scanned: 900), Meta(id: "a2", time: "2026-11-12T11:00:00Z", root: "/A", scanned: 110), Meta(id: "a1", time: "2026-11-12T10:00:00Z", root: "/A", scanned: 100)]
        let state = HistoryState()
        state.reconcile(in: all, preferred: all[1])
        XCTAssertEqual(state.snapshots(in: all).map(\.id), ["a2", "a1"])
        XCTAssertEqual(state.from, "a1")
        XCTAssertEqual(state.to, "a2")
        state.source = .init(all[0])
        state.reconcile(in: all, preferred: nil)
        XCTAssertEqual(state.to, "b1")
        XCTAssertEqual(state.from, "")
    }

    func testSamePathWithDifferentFilesystemIdentitiesHasSeparateHistory() {
        let path = "/Volumes/Archive"
        let newest = Meta(id: "new", time: "2026-11-12T12:00:00Z", root: path, rootIdentity: "volume-b")
        let first = Meta(id: "first", time: "2026-11-12T11:00:00Z", root: path, rootIdentity: "volume-a")
        let legacy = Meta(id: "legacy", time: "2026-11-12T10:30:00Z", root: path)
        let second = Meta(id: "second", time: "2026-11-12T10:00:00Z", root: path, rootIdentity: "volume-a")
        let all = [newest, first, legacy, second]
        let state = HistoryState()
        state.reconcile(in: all, preferred: first)
        XCTAssertEqual(state.snapshots(in: all).map(\.id), ["first", "second"])
        XCTAssertEqual(state.from, "second")
        state.pick(newest, in: all)
        XCTAssertEqual(state.to, "first")
        state.source = .init(newest)
        state.reconcile(in: all, preferred: first)
        XCTAssertEqual(state.to, "new")
        XCTAssertEqual(state.from, "")
        state.source = .init(legacy)
        state.reconcile(in: all, preferred: nil)
        XCTAssertEqual(state.snapshots(in: all).map(\.id), ["legacy"])
    }
}
