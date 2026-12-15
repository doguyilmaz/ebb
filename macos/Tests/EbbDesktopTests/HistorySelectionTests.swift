import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class HistorySelectionTests: XCTestCase {
    func testEnteringHistoryResolvesSavedScansBeforeTheFirstLayout() {
        let store = EbbStore()
        store.history = [HistoryWorkspaceFixture.to, HistoryWorkspaceFixture.from]
        store.setDisplayedSection(.history)
        let state = store.historyState
        XCTAssertEqual(state.snapshots(in: store.history), store.history)
        XCTAssertEqual([state.from, state.to], ["from", "to"])
        (state.from, state.to) = (state.to, state.from)
        store.setDisplayedSection(.overview)
        store.setDisplayedSection(.history)
        XCTAssertEqual([state.from, state.to], ["to", "from"])
    }

    func testFilteredRowsFollowTheCurrentComparisonAndResult() {
        let store = HistoryWorkspaceFixture.store(variant: "ready")
        let state = store.historyState
        let key = store.historyComparisonKey
        state.diff = HistoryWorkspaceFixture.diff(count: 4)
        XCTAssertEqual(state.rows(for: key).count, 4)
        state.changeFilter = .grew
        XCTAssertEqual(state.rows(for: key).count, 2)
        state.filter = "Project 3"
        XCTAssertEqual(state.rows(for: key).map(\.path), ["/SampleDisk/Projects/Project 3"])
        state.comparisonAttempt += 1
        XCTAssertTrue(state.rows(for: store.historyComparisonKey).isEmpty)
        state.diff = HistoryWorkspaceFixture.diff(count: 2)
        XCTAssertTrue(state.rows(for: key).isEmpty)
        state.filter = ""
        XCTAssertEqual(state.rows(for: key).count, 1)
        state.clearComparison()
        XCTAssertTrue(state.rows(for: key).isEmpty)
    }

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

    func testPreviousScanIsTheNextOlderScanOfTheSameSource() {
        let other = Meta(id: "b1", time: "2026-11-12T12:00:00Z", root: "/B", scanned: 900)
        let third = Meta(id: "a3", time: "2026-11-12T11:30:00Z", root: "/A", scanned: 130)
        let second = Meta(id: "a2", time: "2026-11-12T11:00:00Z", root: "/A", scanned: 110)
        let first = Meta(id: "a1", time: "2026-11-12T10:00:00Z", root: "/A", scanned: 100)
        let store = EbbStore()
        store.history = [other, third, second, first]
        XCTAssertEqual(store.previousScan(before: third)?.id, "a2")
        XCTAssertEqual(store.previousScan(before: second)?.id, "a1")
        XCTAssertNil(store.previousScan(before: first))
        XCTAssertNil(store.previousScan(before: other))
        XCTAssertNil(store.previousScan(before: Meta(id: "a4", time: "2026-11-12T12:30:00Z", root: "/A", scanned: 140)))
        XCTAssertNil(store.comparablePreviousScan(before: third), "A change under 10 MB is not reported")
        let grown = Meta(id: "a5", time: "2026-11-12T13:00:00Z", root: "/A", scanned: 30_000_130)
        store.history = [grown, third]
        XCTAssertEqual(store.comparablePreviousScan(before: grown)?.id, "a3")
    }

    func testSecondScanArrivingAfterTheFirstKeepsOlderAsFromAndNewerAsTo() {
        let first = Meta(id: "s1", time: "2026-11-12T10:00:00Z", root: "/A", scanned: 100)
        let second = Meta(id: "s2", time: "2026-11-12T11:00:00Z", root: "/A", scanned: 110)
        let store = EbbStore()
        let state = store.historyState
        store.history = [first]
        state.reconcile(in: store.history, preferred: first)
        XCTAssertEqual(state.to, "s1")
        XCTAssertEqual(state.from, "")
        store.history = [second, first]
        state.reconcile(in: store.history, preferred: second)
        XCTAssertEqual(state.from, "s1")
        XCTAssertEqual(state.to, "s2")
        XCTAssertEqual(store.historyComparisonKey.from, "s1")
        XCTAssertEqual(store.historyComparisonKey.to, "s2")
    }

    func testReconcileKeepsAValidIntentionalPairWhenANewerScanArrives() {
        let oldest = Meta(id: "s1", time: "2026-11-12T10:00:00Z", root: "/A")
        let middle = Meta(id: "s2", time: "2026-11-12T11:00:00Z", root: "/A")
        let newest = Meta(id: "s3", time: "2026-11-12T12:00:00Z", root: "/A")
        let state = HistoryState()
        state.reconcile(in: [middle, oldest], preferred: middle)
        (state.from, state.to) = (state.to, state.from)
        XCTAssertEqual([state.from, state.to], ["s2", "s1"])
        state.reconcile(in: [newest, middle, oldest], preferred: newest)
        XCTAssertEqual([state.from, state.to], ["s2", "s1"])
    }

    func testDroppedFromScanChoosesNearestOlderScanBeforeAnyNewerOne() {
        let all = [Meta(id: "s3", time: "2026-11-12T12:00:00Z", root: "/A"), Meta(id: "s2", time: "2026-11-12T11:00:00Z", root: "/A"), Meta(id: "s1", time: "2026-11-12T10:00:00Z", root: "/A")]
        let state = HistoryState()
        state.source = .init(all[0]); state.to = "s2"; state.from = "gone"
        state.reconcile(in: all, preferred: nil)
        XCTAssertEqual([state.from, state.to], ["s1", "s2"])
        state.to = "s1"; state.from = "gone"
        state.reconcile(in: all, preferred: nil)
        XCTAssertEqual([state.from, state.to], ["s1", "s3"])
    }
}
