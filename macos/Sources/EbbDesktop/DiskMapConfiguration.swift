import EbbCore

struct DiskMapConfiguration: Equatable {
    private(set) var root: DiskNode
    let base: String
    let mode: ExplorerMode
    let unique: Bool
    let age: Bool
    let now: Double
    let canGoUp: Bool
    let reduceMotion: Bool
    var overviewStyle: OverviewStyle = .rings
    private(set) var overviewSlots: [Int] = []
    var interactionRevision = 0
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.age == rhs.age && lhs.now == rhs.now && lhs.canGoUp == rhs.canGoUp &&
            lhs.reduceMotion == rhs.reduceMotion && lhs.interactionRevision == rhs.interactionRevision && lhs.layoutKey == rhs.layoutKey
    }

    var layoutKey: DiskMapLayoutKey { DiskMapLayoutKey(root: root, base: base, mode: mode, unique: unique, overviewStyle: overviewStyle, overviewSlots: overviewSlots) }

    func overview(expanded: Bool) -> Self {
        guard !expanded, overviewStyle.patterned, let children = root.children else { return self }
        var limit = overviewStyle == .mosaic ? 5 : 11
        guard children.count > limit + 1 else { return self }
        let visible = children.indices.filter { children[$0].alloc > 0 }
        guard visible.count > limit + 1 else { return self }
        let items = visible.filter { !children[$0].isMapSummary }
            .sorted { children[$0].alloc > children[$1].alloc }
        if overviewStyle == .orbit {
            let target = Double(root.alloc) * 0.8
            var covered = items.prefix(limit).reduce(0.0) { $0 + Double(children[$1].alloc) }
            while covered < target, limit < min(items.count, 36) {
                covered += Double(children[items[limit]].alloc)
                limit += 1
            }
            guard visible.count > limit + 1 else { return self }
        }
        let slots = Array(items.prefix(limit))
        guard let summary = root.overviewKeeping(slots) else { return self }
        var value = self
        value.root = summary
        value.overviewSlots = slots
        return value
    }
}
