enum EbbCategory {
    static func title(_ key: String) -> String {
        ["package-cache": "Package caches", "build-artifact": "Build output", "simulator": "Simulators",
         "sdk": "SDKs and Xcode", "stale-project": "Untouched projects", "app-cache": "App caches",
         "logs": "Logs", "installer": "Installers", "large-file": "Large files", "trash": "Trash",
         "leftover": "App leftovers", "duplicate": "Duplicates", "snapshot": "Time Machine",
         "growth": "Recent growth", "user-data": "Your data", "yours": "Your files",
         "apps": "Applications", "unclaimed": "Everything else"][key] ?? key
    }
}
