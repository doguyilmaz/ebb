import EbbCore
import Foundation

struct ContentsProjection {
    private let children: [DiskNode]?
    private let path: String
    private let sort: ContentsSort
    private let locale: Locale
    private let ordered: [ExploreFolderEntry]
    private var match: (query: String, rows: ContentsRows)?

    init(root: DiskNode, path: String, sort: ContentsSort, locale: Locale) {
        children = root.children
        self.path = path
        self.sort = sort
        self.locale = locale
        ordered = ExploreFolderEntry.listing(root: root, base: path, query: "", unique: sort.unique, order: sort.order)
    }

    func matches(root: DiskNode, path: String, sort: ContentsSort, locale: Locale) -> Bool {
        FilePathKey.matches(self.path, path) && self.sort == sort && self.locale == locale && children == root.children
    }

    mutating func rows(matching filter: String) -> ContentsRows {
        if let match, match.query == filter { return match.rows }
        let visible = filter.isEmpty ? ordered : ordered.filter { $0.matches(filter) }
        let rows = ContentsRows(visible: visible, total: ordered.count)
        match = (filter, rows)
        return rows
    }

    func entry(for item: DiskMapHoverItem) -> ExploreFolderEntry? { ordered.first { $0.id == item } }
}
