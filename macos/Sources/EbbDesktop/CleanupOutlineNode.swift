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
            if group.findings.count == 1, let finding = group.findings.first {
                finding.ignored ? "1 item · Ignored" : !finding.canReview ? "1 item · Guidance only" : "1 item · \(finding.cleanupSafetyTitle)"
            } else { "\(group.findings.count) cleanup items" }
        case .finding(let finding): finding.ignored ? "Ignored · \(finding.cleanupSafetyTitle)" : finding.actions.first?.kind == "manual" ? "Guidance · \(finding.cleanupSafetyTitle)" : finding.cleanupSafetyTitle
        }
    }
    var bytes: UInt64 {
        switch content { case .category(let group): group.bytes; case .finding(let finding): finding.bytes }
    }
    var category: String {
        switch content { case .category(let group): group.category; case .finding(let finding): finding.category }
    }
}
