import EbbCore

struct DiskMapHoverItem: Hashable, Sendable {
    private let key: FilePathKey
    var path: String { key.path }
    let nodeID: UInt64
    let kind: Int
    init(node: DiskNode, path: String) { key = FilePathKey(path: path); nodeID = node.id; kind = node.kind }
}
