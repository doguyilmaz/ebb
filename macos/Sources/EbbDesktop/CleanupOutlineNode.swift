import EbbCore

final class CleanupOutlineNode {
    struct Subtitle {
        let action: String
        var context: String?
        var warns = false

        var text: String { context.map { action + " · " + $0 } ?? action }
    }

    let key: String
    let content: CleanupOutlineContent
    var childCount: Int {
        if case .category(let group) = content { return group.findings.count }
        return 0
    }
    private(set) var children: [CleanupOutlineNode]?

    let eligibleIDs: Set<String>

    init(group: CleanupGroup) {
        key = "category:" + group.category
        content = .category(group)
        eligibleIDs = group.eligibleIDs
    }

    init(finding: FindingView) {
        key = "finding:" + finding.id
        content = .finding(finding)
        eligibleIDs = finding.canReview ? [finding.id] : []
    }

    func loadChildren() -> [CleanupOutlineNode] {
        if let children { return children }
        guard case .category(let group) = content else { return [] }
        let rows = group.findings.map(CleanupOutlineNode.init(finding:))
        children = rows
        return rows
    }

    var title: String {
        switch content { case .category(let group): EbbCategory.title(group.category); case .finding(let finding): finding.title }
    }
    func subtitle(checked: Bool = false) -> Subtitle {
        switch content {
        case .category(let group):
            if group.findings.count == 1, let finding = group.findings.first {
                return Subtitle(action: finding.cleanupActionTitle, context: "1 suggestion",
                                warns: CleanupFindingOutcome(finding: finding) == .permanent)
            }
            let count = "\(group.findings.count.formatted()) suggestions"
            return Subtitle(action: count, context: eligibleIDs.count < group.findings.count ? "\(eligibleIDs.count.formatted()) removable" : nil)
        case .finding(let finding):
            let context: String?
            if finding.canReview && finding.keptLocations > 0 { context = "\(finding.keptLocations.formatted()) kept" }
            else { context = finding.canReview && !checked ? finding.cleanupSafetyTitle : nil }
            return Subtitle(action: finding.cleanupActionTitle, context: context,
                            warns: CleanupFindingOutcome(finding: finding) == .permanent)
        }
    }
    var bytes: UInt64 {
        switch content { case .category(let group): group.bytes; case .finding(let finding): finding.bytes }
    }
    var reviewBytes: UInt64 {
        switch content { case .category(let group): group.findings.reduce(0) { $0.addingBytes($1.reviewBytes) }; case .finding(let finding): finding.reviewBytes }
    }
    var isKept: Bool {
        switch content { case .category(let group): group.findings.allSatisfy(\.isKept); case .finding(let finding): finding.isKept }
    }
    var category: String {
        switch content { case .category(let group): group.category; case .finding(let finding): finding.category }
    }
}
