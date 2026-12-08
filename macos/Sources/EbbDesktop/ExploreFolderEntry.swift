import EbbCore
import Foundation

struct ExploreFolderEntry: Identifiable, Equatable {
    let node: DiskNode
    let path: String
    let paletteIndex: Int
    var id: DiskMapHoverItem { DiskMapHoverItem(node: node, path: path) }

    func matches(_ query: String) -> Bool { query.isEmpty || node.mapTitle.localizedCaseInsensitiveContains(query) }

    static func listing(root: DiskNode, base: String, query: String, unique: Bool, order: ExploreFolderOrder) -> [Self] {
        let prefix = base.hasSuffix("/") ? base : base + "/"
        let entries = (root.children ?? []).enumerated().compactMap { index, node -> Self? in
            guard node.kind < 3 || node.isMapSummary,
                  query.isEmpty || node.mapTitle.localizedCaseInsensitiveContains(query) else { return nil }
            return Self(node: node, path: prefix + node.name, paletteIndex: index)
        }
        return entries.sorted { first, second in
            switch order {
            case .largest:
                let a = unique ? first.node.unique : first.node.alloc, b = unique ? second.node.unique : second.node.alloc
                if a != b { return a > b }
            case .name:
                let result = first.node.mapTitle.localizedStandardCompare(second.node.mapTitle)
                if result != .orderedSame { return result == .orderedAscending }
            case .files:
                if first.node.files != second.node.files { return first.node.files > second.node.files }
            }
            return first.paletteIndex < second.paletteIndex
        }
    }
}
