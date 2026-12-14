import EbbCore

struct DiskMapConfiguration: Equatable {
    let root: DiskNode
    let base: String
    let mode: ExplorerMode
    let unique: Bool
    let age: Bool
    let now: Double
    let canGoUp: Bool
    let reduceMotion: Bool
    var overviewStyle: OverviewStyle = .rings
    var interactionRevision = 0
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.age == rhs.age && lhs.now == rhs.now && lhs.canGoUp == rhs.canGoUp &&
            lhs.reduceMotion == rhs.reduceMotion && lhs.interactionRevision == rhs.interactionRevision && lhs.layoutKey == rhs.layoutKey
    }

    var layoutKey: DiskMapLayoutKey { DiskMapLayoutKey(root: root, base: base, mode: mode, unique: unique, overviewStyle: overviewStyle) }
}
