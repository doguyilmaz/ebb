import EbbCore

struct HistoryComparisonKey: Hashable {
    let client: ObjectIdentifier?
    let source: HistoryScanSource?
    let from: String
    let to: String
    let revision: Int
    let attempt: Int

    func matches(_ result: DiffResponse) -> Bool {
        guard let source, let earlier = result.from else { return false }
        return earlier.id == from && result.to.id == to && source.contains(earlier) && source.contains(result.to)
    }
}

extension EbbStore {
    var historyComparisonKey: HistoryComparisonKey {
        .init(client: client.map(ObjectIdentifier.init), source: historyState.source, from: historyState.from, to: historyState.to,
            revision: resultsRevision, attempt: historyState.comparisonAttempt)
    }
}
