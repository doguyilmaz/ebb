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

    init(key: String, title: String, detail: String, symbol: String, bytes: UInt64?, path: String? = nil, keptReason: String? = nil, children: [AppFileNode] = []) {
        self.key = key
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.bytes = bytes
        self.path = path
        self.keptReason = keptReason
        self.children = children
        removablePaths = path.map { keptReason == nil ? [$0] : [] } ?? children.reduce(into: Set<String>()) { $0.formUnion($1.removablePaths) }
    }
}
