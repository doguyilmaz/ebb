import EbbCore
import Foundation
import Testing
@testable import EbbDesktop

@MainActor
struct HistoryComparisonBehaviorTests {
    @Test func filtersSearchTheCompleteResponseAndNeverTreatTheRootAsAChangedFolder() {
        let to = Meta(id: "new", time: "2026-11-14T10:00:00Z", root: "/SampleDisk")
        let diff = DiffResponse(to: to, changes: [.init(path: to.root, delta: 100), .init(path: "/SampleDisk/unchanged", delta: 0), .init(path: "/SampleDisk/東京", delta: 40), .init(path: "/SampleDisk/Archive/Old", delta: -30)])
        #expect(HistoryChangeListing.rows(in: diff).count == 2)
        #expect(HistoryChangeListing.rows(in: diff, filter: .grew).map(\.path) == ["/SampleDisk/東京"])
        #expect(HistoryChangeListing.rows(in: diff, filter: .shrank).map(\.path) == ["/SampleDisk/Archive/Old"])
        #expect(HistoryChangeListing.rows(in: diff, query: " archive ").map(\.path) == ["/SampleDisk/Archive/Old"])
        #expect(HistoryChangeListing.rows(in: diff, query: "東京").count == 1)
    }

    @Test func clearingAComparisonInvalidatesAnUncancelledRequest() async {
        let state = HistoryState(), gate = HistoryComparisonReadGate()
        let task = Task { await state.loadComparison { try await gate.read() } }
        await gate.waitUntilHeld(); state.clearComparison()
        await gate.release(.success(.init(to: Meta(id: "old", time: "2026-11-14T10:00:00Z", root: "/SampleDisk"))))
        await task.value
        #expect(state.diff == nil && state.error == nil && !state.loading)
    }

    @Test func cancellingTheCurrentComparisonReleasesItsLoadingState() async {
        let state = HistoryState(), gate = HistoryComparisonReadGate()
        let task = Task { await state.loadComparison { try await gate.read() } }
        await gate.waitUntilHeld(); task.cancel()
        await gate.release(.failure(CancellationError())); await task.value
        #expect(state.diff == nil && state.error == nil && !state.loading)
    }
}
