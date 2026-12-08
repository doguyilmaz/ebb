enum HistoryChangeFilter: String, CaseIterable {
    case all, grew, shrank
    var title: String { switch self { case .all: "All changes"; case .grew: "Grew"; case .shrank: "Shrank" } }
}
