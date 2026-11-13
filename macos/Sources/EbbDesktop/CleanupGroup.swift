import EbbCore

struct CleanupGroup: Identifiable {
    let category: String
    let findings: [FindingView]
    var id: String { category }
    var bytes: UInt64 { findings.reduce(0) { $0 + $1.bytes } }
    var eligibleIDs: Set<String> { Set(findings.filter(\.canReview).map(\.id)) }

    static func grouped(_ findings: [FindingView]) -> [CleanupGroup] {
        Dictionary(grouping: findings, by: \.category).map { CleanupGroup(category: $0.key, findings: $0.value) }
            .sorted { $0.bytes == $1.bytes ? $0.category < $1.category : $0.bytes > $1.bytes }
    }

    func selection(in selected: Set<String>) -> CleanupGroupSelection {
        let eligible = eligibleIDs
        let count = selected.intersection(eligible).count
        return count == 0 ? .none : count == eligible.count ? .all : .partial
    }

    func toggle(in selected: inout Set<String>) {
        let eligible = eligibleIDs
        if !eligible.isEmpty && eligible.isSubset(of: selected) { selected.subtract(eligible) }
        else { selected.formUnion(eligible) }
    }
}
