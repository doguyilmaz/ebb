import Foundation

final class AppFileNode: NSObject {
    let key: String
    let title: String
    let detail: String
    let symbol: String
    let bytes: UInt64?
    let path: String?
    let keptReason: String?
    let children: [AppFileNode]
    let removablePaths: Set<String>
    let groupSelectionPaths: Set<String>
    let evidence: AppFileEvidence
    var individualSelectionCount: Int { removablePaths.count - groupSelectionPaths.count }

    init(key: String, title: String, detail: String, symbol: String, bytes: UInt64?, path: String? = nil, keptReason: String? = nil,
         children: [AppFileNode] = [], evidence: AppFileEvidence = .init(), allowsGroupSelection: Bool = true) {
        self.key = key
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.bytes = bytes
        self.path = path
        self.keptReason = keptReason
        self.children = children
        self.evidence = evidence
        if let path {
            removablePaths = keptReason == nil ? [path] : []
            groupSelectionPaths = allowsGroupSelection ? removablePaths : []
        } else {
            removablePaths = children.reduce(into: Set<String>()) { $0.formUnion($1.removablePaths) }
            groupSelectionPaths = children.allSatisfy { $0.individualSelectionCount == 0 }
                ? removablePaths
                : children.reduce(into: Set<String>()) { $0.formUnion($1.groupSelectionPaths) }
        }
    }
}
