enum BrewWork: Equatable {
    case reading, refreshing, upgrading(String), stopping
    var title: String {
        switch self {
        case .reading: "Reading Homebrew…"
        case .refreshing: "Refreshing Homebrew’s catalog…"
        case .upgrading(let name): "Updating \(name)…"
        case .stopping: "Stopping Homebrew…"
        }
    }
}
