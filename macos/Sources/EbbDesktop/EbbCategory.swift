enum EbbCategory {
    static func title(_ key: String) -> String {
        ["package-cache": "Package caches", "build-artifact": "Build output", "simulator": "Simulators",
         "sdk": "Developer tools", "stale-project": "Old projects", "app-cache": "App caches",
         "logs": "Logs & reports", "installer": "Installers", "large-file": "Large files", "trash": "Trash",
         "leftover": "App leftovers", "duplicate": "Duplicates", "snapshot": "Time Machine",
         "growth": "Recent growth", "user-data": "Your data", "yours": "Your files",
         "apps": "Applications", "unclaimed": "Everything else", "developer": "Developer files"][key] ?? key
    }

    static func matches(_ category: String, filter: String?) -> Bool {
        guard let filter else { return true }
        if filter == "developer" { return ["package-cache", "build-artifact", "simulator", "sdk", "stale-project"].contains(category) }
        return category == filter
    }

    static func symbol(_ key: String) -> String {
        switch key {
        case "package-cache", "app-cache": "archivebox"
        case "build-artifact", "stale-project", "sdk": "hammer"
        case "installer": "shippingbox"
        case "logs": "doc.text"
        case "trash": "trash"
        case "leftover", "apps": "app"
        case "duplicate": "doc.on.doc"
        case "snapshot": "clock.arrow.circlepath"
        default: "folder"
        }
    }
}
