enum ExploreFolderOrder: String, CaseIterable, Identifiable {
    case largest, name, files
    var id: Self { self }
    var title: String {
        switch self {
        case .largest: "Largest first"
        case .name: "Name A–Z"
        case .files: "Most files"
        }
    }
}
