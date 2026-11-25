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

    @Test func comparisonRequiresTheActivePairAndMatchingRecordedSource() async {
        let earlier = Meta(id: "earlier", time: "", root: "/Archive", rootIdentity: "volume-a")
        let later = Meta(id: "later", time: "", root: earlier.root, rootIdentity: "volume-a")
        let replaced = Meta(id: earlier.id, time: "", root: earlier.root, rootIdentity: "volume-b")
        let state = HistoryState()
        let key = HistoryComparisonKey(client: nil, source: .init(later), from: earlier.id, to: later.id, revision: 2, attempt: 0)
        await state.loadComparison(for: key) { .init(from: replaced, to: later) }
        #expect(state.diff == nil)
        #expect(state.error != nil)
        await state.loadComparison(for: key) { .init(from: earlier, to: later) }
        #expect(state.comparison(for: key)?.from == earlier)
        let obsolete = HistoryComparisonKey(client: nil, source: key.source, from: earlier.id, to: later.id, revision: 1, attempt: 0)
        #expect(state.comparison(for: obsolete) == nil)
        #expect(key.source?.containsFolder("/Archive/Clients") == true)
        #expect(key.source?.containsFolder("/Archive/../Elsewhere") == false)
        #expect(key.source?.containsFolder("/Archive2/Clients") == false)
        let privatePath = HistoryScanSource(Meta(id: "temp", time: "", root: "/private/tmp/Studio History"))
        #expect(privatePath.containsFolder("/private/tmp/Studio History/Projects/Design"))
        #expect(!privatePath.containsFolder("/tmp/Studio History/Projects/Design"))
        #expect(!privatePath.containsFolder("/private/tmp/Studio History/Projects//Design"))
    }
}
