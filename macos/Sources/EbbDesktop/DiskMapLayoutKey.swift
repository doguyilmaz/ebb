import EbbCore

struct DiskMapLayoutKey: Equatable {
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.overviewStyle == rhs.overviewStyle && lhs.overviewSlots == rhs.overviewSlots &&
            lhs.mode == rhs.mode && lhs.unique == rhs.unique && FilePathKey.matches(lhs.base, rhs.base) && lhs.root == rhs.root
    }

    let root: DiskNode
    let base: String
    let mode: ExplorerMode
    let unique: Bool
    var overviewStyle: OverviewStyle = .rings
    var overviewSlots: [Int] = []
}
