import EbbCore

struct StorageDashboardReading {
    let snapshot: Meta
    let revision: Int
    let previous: Meta?
    let changes: DashboardChanges
    let capacityPhase: OverviewReadPhase
    let disk: StorageBreakdown?
    let mapPhase: OverviewReadPhase
    let slice: DiskSlice?
    let agesPhase: OverviewReadPhase
    let ageBuckets: [AgeBucket]
    let findingsPhase: OverviewReadPhase
    let suggestions: Int
    let reclaimable: UInt64

    @MainActor init(store: EbbStore, snapshot: Meta) {
        self.snapshot = snapshot
        revision = store.resultsRevision
        previous = store.comparablePreviousScan(before: snapshot)
        changes = DashboardChanges(snapshot: snapshot, previous: previous, comparison: store.latestDiff)
        capacityPhase = store.overviewPhase(.capacity)
        disk = capacityPhase == .ready ? store.volume : nil
        mapPhase = store.overviewPhase(.map)
        slice = mapPhase == .ready && store.overviewSlice?.path == snapshot.root ? store.overviewSlice : nil
        agesPhase = store.overviewPhase(.ages)
        ageBuckets = agesPhase == .ready ? store.ages?.buckets ?? [] : []
        findingsPhase = store.overviewPhase(.findings)
        suggestions = findingsPhase == .ready ? store.findings.lazy.filter(\.canReview).count : 0
        reclaimable = findingsPhase == .ready ? store.reclaimable : 0
    }
}
