import EbbCore

final class CleanupOutlineNode {
    let key: String
    let content: CleanupOutlineContent
    let children: [CleanupOutlineNode]
    let eligibleIDs: Set<String>

    init(group: CleanupGroup) {
        key = "category:" + group.category
        content = .category(group)
        children = group.findings.map { CleanupOutlineNode(finding: $0) }
        eligibleIDs = group.eligibleIDs
    }

    init(finding: FindingView) {
        key = "finding:" + finding.id
        content = .finding(finding)
        children = []
        eligibleIDs = finding.canReview ? [finding.id] : []
    }

    var title: String {
        switch content { case .category(let group): EbbCategory.title(group.category); case .finding(let finding): finding.title }
    }
    var detail: String {
        switch content {
        case .category(let group):
            if group.findings.count == 1, let finding = group.findings.first { return "1 item · " + finding.cleanupActionTitle }
            let count = "\(group.findings.count.formatted()) items"
            return eligibleIDs.count < group.findings.count ? "\(count) · \(eligibleIDs.count.formatted()) to review" : count
        case .finding(let finding):
            if finding.canReview && finding.keptLocations > 0 { return "\(finding.cleanupActionTitle) · \(finding.keptLocations.formatted()) kept" }
            return finding.canReview ? "\(finding.cleanupActionTitle) · \(finding.cleanupSafetyTitle)" : finding.cleanupActionTitle
        }
    }
    var bytes: UInt64 {
        switch content { case .category(let group): group.bytes; case .finding(let finding): finding.bytes }
    }
    var reviewBytes: UInt64 {
        switch content { case .category(let group): group.findings.reduce(0) { $0 + $1.reviewBytes }; case .finding(let finding): finding.reviewBytes }
    }
    var isKept: Bool {
        switch content { case .category(let group): group.findings.allSatisfy(\.isKept); case .finding(let finding): finding.isKept }
    }
    var category: String {
        switch content { case .category(let group): group.category; case .finding(let finding): finding.category }
    }
}
