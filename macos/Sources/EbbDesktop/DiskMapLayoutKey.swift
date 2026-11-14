import EbbCore

struct DiskMapLayoutKey: Equatable {
    let root: DiskNode
    let base: String
    let mode: ExplorerMode
    let unique: Bool
}
