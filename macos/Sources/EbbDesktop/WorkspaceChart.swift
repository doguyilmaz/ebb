enum WorkspaceChart: String, CaseIterable {
    case capacity, overviewMap, ages, categories, explorer, history, sources

    var title: String {
        switch self {
        case .capacity: "Volume capacity"
        case .overviewMap: "Scanned folders"
        case .ages: "Age distribution"
        case .categories: "Cleanup by kind"
        case .explorer: "Folder map"
        case .history: "Scan history"
        case .sources: "Space sources"
        }
    }
}
