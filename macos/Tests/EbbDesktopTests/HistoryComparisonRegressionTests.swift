import EbbCore
import Foundation
import Testing
@testable import EbbDesktop

@MainActor
struct HistoryComparisonRegressionTests {
    @Test func everyReturnedChangeRemainsAvailableBeyondFortyRows() {
        let to = Meta(id: "new", time: "2026-11-14T10:00:00Z", root: "/SampleDisk")
        let changes = (0..<120).map { Change(path: "/SampleDisk/Folder-\($0)", before: 20 << 20, after: 40 << 20, delta: 20 << 20) }
        let rows = HistoryChangeListing.rows(in: .init(to: to, changes: changes))
        #expect(rows.count == 120)
        #expect(rows.last?.path == "/SampleDisk/Folder-119")
    }

    @Test func anOlderUncancelledComparisonCannotReplaceTheNewSelection() async {
        let state = HistoryState()
        let gate = HistoryComparisonReadGate()
        let old = Task { await state.loadComparison { try await gate.read() } }
        await gate.waitUntilHeld()
        let newer = DiffResponse(to: Meta(id: "new", time: "2026-11-14T10:00:00Z", root: "/SampleDisk"))
        await state.loadComparison { newer }
        await gate.release(.success(.init(to: Meta(id: "old", time: "2026-11-13T10:00:00Z", root: "/SampleDisk"))))
        await old.value
        #expect(state.diff?.to.id == "new")
    }

    @Test func anOldFailureCannotClearNewLoadingOrSetItsError() async {
        let state = HistoryState()
        let first = HistoryComparisonReadGate(), second = HistoryComparisonReadGate()
        let old = Task { await state.loadComparison { try await first.read() } }
        await first.waitUntilHeld()
        let current = Task { await state.loadComparison { try await second.read() } }
        await second.waitUntilHeld()
        await first.release(.failure(URLError(.cannotConnectToHost))); await old.value
        #expect(state.loading)
        #expect(state.error == nil)
        await second.release(.success(.init(to: Meta(id: "new", time: "2026-11-14T10:00:00Z", root: "/SampleDisk")))); await current.value
    }
}
