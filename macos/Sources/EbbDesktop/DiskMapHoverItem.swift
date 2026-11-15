import EbbCore

struct DiskMapHoverItem: Hashable, Sendable {
    let path: String
    let nodeID: UInt64
    let kind: Int
    init(node: DiskNode, path: String) { self.path = path; nodeID = node.id; kind = node.kind }
}
