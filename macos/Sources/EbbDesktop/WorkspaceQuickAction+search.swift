extension WorkspaceQuickAction {
    var searchKeywords: [String] {
        switch self {
        case .cleanup: ["clean", "cleanup", "cache", "caches", "logs", "free space"]
        case .apps: ["uninstall", "remove app", "delete app", "reset app", "application", "program"]
        case .largeFiles: ["big files", "largest", "large", "size", "disk space"]
        case .developer: ["developer", "build", "node modules", "node_modules", "npm", "bun", "xcode", "sdk"]
        case .leftovers: ["orphan", "orphaned", "leftover", "uninstalled", "app remains", "review app leftovers"]
        case .duplicates: ["duplicate", "identical", "exact copies", "exact duplicates", "matching copies", "keep one"]
        case .background: ["startup", "start up", "login items", "launch agents", "daemon", "helpers"]
        case .maintenance: ["thumbnail", "thumbnails", "preview", "quick look", "finder", "spotlight", "indexing"]
        case .systemActivity: ["cpu", "memory", "ram", "process", "slow", "performance", "network", "disk activity"]
        }
    }

    var searchHint: String {
        switch self {
        case .cleanup: "Review before removing anything"
        case .apps: "Choose an app and its related files"
        case .largeFiles: "Largest files from your last scan"
        case .developer: "Build files, package caches and SDKs"
        case .leftovers: "Review candidates from a disk scan"
        case .duplicates: "Choose which identical copy to keep"
        case .background: "Launch agents and app helpers"
        case .maintenance: "Finder previews and folder search"
        case .systemActivity: "Live CPU, memory, disk and network"
        }
    }
}
