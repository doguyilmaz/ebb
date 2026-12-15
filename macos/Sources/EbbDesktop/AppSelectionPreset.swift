enum AppSelectionPreset: String, CaseIterable, Identifiable {
    case application, applicationAndData, data, caches, recentDocuments

    var id: Self { self }

    var title: String {
        switch self {
        case .application: "App only"
        case .applicationAndData: "App and routine data"
        case .data: "App data only"
        case .caches: "Caches only"
        case .recentDocuments: "Recent document history only"
        }
    }

    var detail: String {
        switch self {
        case .application: "Related files stay in place."
        case .applicationAndData: "Keeps helpers and recent history."
        case .data: "Settings and routine files."
        case .caches: "App and settings stay in place."
        case .recentDocuments: "Shortcuts to recent documents."
        }
    }

    var symbol: String {
        switch self {
        case .application: "app"
        case .applicationAndData: "archivebox"
        case .data: "folder"
        case .caches: "tray"
        case .recentDocuments: "clock"
        }
    }

    func paths(in inventory: AppFileInventory) -> Set<String> {
        switch self {
        case .application: inventory.applicationPaths
        case .applicationAndData:
            inventory.applicationPaths.isEmpty || inventory.resetPaths.isEmpty ? [] : inventory.ordinarySelection
        case .data: inventory.resetPaths
        case .caches: inventory.cachePaths
        case .recentDocuments: inventory.personalHistoryPaths
        }
    }
}
