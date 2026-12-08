import EbbCore
import Foundation
@testable import EbbDesktop

@MainActor
enum HistoryWorkspaceFixture {
    static let root = "/SampleDisk"
    static let from = Meta(id: "from", time: "2026-11-10T10:00:00Z", root: root, scanned: 100_000_000_000)
    static let to = Meta(id: "to", time: "2026-11-14T10:00:00Z", root: root, scanned: 120_000_000_000)
    static func diff(count: Int = 120, long: Bool = false) -> DiffResponse {
        .init(from: from, to: to, changes: (0..<count).map { index in
            let growing = index.isMultiple(of: 2)
            let before = UInt64(index + 10) * 100_000_000
            let delta: Int64 = growing ? 20_000_000 : -20_000_000
            let name = long && index == 0 ? "Müşteri arşivi 東京 — references, final deliverables and project working files — 2026" : "Project \(index + 1)"
            return .init(path: root + "/Projects/" + name, before: before, after: growing ? before + 20_000_000 : before - 20_000_000, delta: delta)
        })
    }
    static func store(variant: String) -> EbbStore {
        let store = EbbStore()
        store.history = variant == "no-history" ? [] : ["single", "expanded-single"].contains(variant) ? [to] : [to, from]
        let state = store.historyState
        state.source = .init(to); state.from = ["single", "expanded-single"].contains(variant) ? "" : from.id; state.to = to.id
        state.comparisonKey = store.historyComparisonKey
        state.diff = diff(long: variant == "long")
        if variant == "loading" { state.diff = nil; state.loading = true }
        if variant == "error" { state.diff = nil; state.error = "The saved scan could not be read. Try the comparison again." }
        if variant == "empty" { state.diff = .init(from: from, to: to) }
        if variant == "no-matches" { state.filter = "no matching folder" }
        if variant == "grew" { state.changeFilter = .grew }
        if variant == "shrank" { state.changeFilter = .shrank }
        if variant == "disconnected" { state.diff = nil }
        return store
    }
}
