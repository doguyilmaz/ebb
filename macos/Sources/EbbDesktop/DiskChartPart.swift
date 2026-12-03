import EbbCore
import Foundation

struct DiskChartPart: Identifiable, Sendable {
    let node: DiskNode
    let path: String
    let start: Double
    let end: Double
    let depth: Int
    let colorIndex: Int
    let siblingIndex: Int
    var nestedFolderSlot: Int? = nil
    var id: String { path + ":" + String(node.id) + ":" + String(depth) }
    var layerKey: FilePathKey { FilePathKey(path: "\(node.kind):" + path) }
    var owningFolder: String { (path as NSString).deletingLastPathComponent }

    static func folderSlot(for node: DiskNode, depth: Int, sibling: Int, parent: Int?) -> Int? {
        guard depth > 1, node.kind == 0 else { return parent }
        return sibling + (parent.map { $0 + 1 } ?? 0)
    }
}
