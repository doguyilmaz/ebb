import EbbCore

struct FolderSnapshot {
    let children: [FileItem]
    let slice: DiskSlice
}
