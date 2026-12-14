import EbbCore

struct DiskMapLayoutKey: Equatable {
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.overviewFlow == rhs.overviewFlow && lhs.mode == rhs.mode && lhs.unique == rhs.unique && FilePathKey.matches(lhs.base, rhs.base) && lhs.root == rhs.root
    }

    let root: DiskNode
    let base: String
    let mode: ExplorerMode
    let unique: Bool
    var overviewFlow = false
}
