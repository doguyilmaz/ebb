import EbbCore

extension CleanupProtection {
    static let symbol = "lock"

    var title: String {
        if case .recordedEntry = self { return reason }
        if self == .topLevelFolder { return reason }
        return self == .unknown ? "Kept by protection" : "Kept · " + reason
    }

    var reason: String {
        switch self {
        case .recordedEntry("missing"): "No longer here"
        case .recordedEntry("changed"): "Changed since scan"
        case .recordedEntry: "Couldn’t verify item"
        case .onlineOnly: "Online only"
        case .cloud: "Cloud location"
        case .containsCloud: "Contains synced items"
        case .folderRule: "Folder rule"
        case .containsRule: "Contains protected items"
        case .topLevelFolder: "Open to choose what to remove"
        case .readOnlyVolume: "Read-only disk"
        case .unknown: "Protected"
        }
    }

    var explanation: String {
        switch self {
        case .recordedEntry("missing"): "The scan recorded this item here. The latest folder listing no longer contains it."
        case .recordedEntry("changed"): "The item at this path differs from the saved scan. Scan again before choosing it for cleanup."
        case .recordedEntry: "ebb couldn’t verify this item in the latest folder listing. These details come from the saved scan."
        case .onlineOnly: "This item hasn’t been downloaded. ebb keeps it in place."
        case .cloud: "Cleanup keeps files in this cloud location."
        case .containsCloud: "Removing this folder would also remove synced files."
        case .folderRule: "A rule in Settings → Protection keeps this item in place."
        case .containsRule: "Removing this folder would also remove an item you’ve chosen to keep."
        case .topLevelFolder: "ebb keeps this folder itself. Open it and tick what you want to remove inside."
        case .readOnlyVolume: "This disk is mounted read-only."
        case .unknown: "Cleanup keeps this item in place."
        }
    }
}
