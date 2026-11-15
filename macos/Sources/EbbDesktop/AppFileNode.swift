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
    let evidence: AppFileEvidence

    init(key: String, title: String, detail: String, symbol: String, bytes: UInt64?, path: String? = nil, keptReason: String? = nil, children: [AppFileNode] = [], evidence: AppFileEvidence = .init()) {
        self.key = key
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.bytes = bytes
        self.path = path
        self.keptReason = keptReason
        self.children = children
        self.evidence = evidence
        removablePaths = path.map { keptReason == nil ? [$0] : [] } ?? children.reduce(into: Set<String>()) { $0.formUnion($1.removablePaths) }
    }
}
