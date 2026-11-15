import EbbCore

struct FolderSnapshot {
    let children: [FileItem]
    let slice: DiskSlice
    let hasLegacyChildren: Bool

    init(children: [FileItem], slice: DiskSlice, hasLegacyChildren: Bool = true) {
        self.children = children; self.slice = slice; self.hasLegacyChildren = hasLegacyChildren
    }
}
