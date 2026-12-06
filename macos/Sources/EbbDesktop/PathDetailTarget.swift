import EbbCore
import Foundation

struct PathDetailTarget: Sendable, Equatable {
    let path: String
    let layout: PathDetailLayout
    let recordedItem: FileItem?

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.path.utf8.elementsEqual(rhs.path.utf8) && lhs.layout == rhs.layout && lhs.recordedItem == rhs.recordedItem
    }

    init(path: String, layout: PathDetailLayout = .standard, recordedItem: FileItem? = nil) {
        self.path = path
        self.layout = layout
        self.recordedItem = recordedItem
    }

    init(item: FileItem, recorded: Bool = false) {
        self.init(path: item.path, layout: item.kind == "file" || item.kind == "link" ? .file : .standard,
                  recordedItem: recorded || item.usesRecordedDetails ? item : nil)
    }

    /// Uses only the already-rendered tree, never filesystem I/O or a second
    /// service request. Summary/out-of-tree nodes remain unknown-sized targets.
    init(path: String, root: DiskNode, base: String) {
        var node = root
        if !FilePathKey.matches(path, base) {
            let prefix = base.hasSuffix("/") ? base : base + "/"
            guard path.utf8.starts(with: prefix.utf8) else { self.init(path: path); return }
            let components = path.utf8.dropFirst(prefix.utf8.count).split(separator: 47, omittingEmptySubsequences: false)
            guard !components.isEmpty, components.count <= 256 else { self.init(path: path); return }
            for component in components {
                let name = String(decoding: component, as: UTF8.self)
                guard !component.isEmpty, name != ".", name != "..",
                      let child = node.children?.first(where: { FilePathKey.matches($0.name, name) && !$0.isMapSummary }) else {
                    self.init(path: path); return
                }
                node = child
            }
        }
        self.init(path: path, layout: (node.kind == 1 || node.kind == 2) && !node.isMapSummary ? .file : .standard)
    }
}
