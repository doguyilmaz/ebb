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
    var id: String { path + ":" + String(node.id) + ":" + String(depth) }
    var layerKey: String { "\(node.kind):" + path }
    var owningFolder: String { (path as NSString).deletingLastPathComponent }
}
