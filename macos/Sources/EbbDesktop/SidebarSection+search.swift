extension SidebarSection {
    var searchKeywords: [String] {
        switch self {
        case .overview: ["storage", "disk overview", "available space"]
        case .explore: ["browse", "files", "folders", "disk map"]
        case .findings: ["cleanup", "cache", "logs", "installers"]
        case .apps: ["applications", "installed apps"]
        case .duplicates: ["identical files", "matching copies"]
        case .sources: ["packages", "sources", "flows", "insights"]
        case .history: ["compare scans", "scan history", "changes over time"]
        case .activity: ["trash", "restore", "undo", "recover", "get files back", "restore deleted file"]
        case .settings: ["preferences", "appearance", "theme", "menu bar"]
        case .background: ["startup", "login items", "helpers"]
        case .maintenance: ["previews", "thumbnails", "spotlight", "folder search", "missing search results"]
        case .systemActivity: ["cpu", "memory", "ram", "processes", "performance", "network", "disk activity"]
        case .homebrew: ["brew", "packages", "updates", "upgrade", "formula", "cask"]
        }
    }
}
