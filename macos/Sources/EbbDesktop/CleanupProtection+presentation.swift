import EbbCore

extension CleanupProtection {
    static let symbol = "lock"

    var title: String {
        self == .unknown ? "Kept by protection" : "Kept · " + reason
    }

    var reason: String {
        switch self {
        case .onlineOnly: "Online only"
        case .cloud: "Cloud location"
        case .containsCloud: "Contains synced items"
        case .folderRule: "Folder rule"
        case .containsRule: "Contains protected items"
        case .readOnlyVolume: "Read-only disk"
        case .unknown: "Protected"
        }
    }

    var explanation: String {
        switch self {
        case .onlineOnly: "This item hasn’t been downloaded. ebb keeps it in place."
        case .cloud: "Cleanup keeps files in this cloud location."
        case .containsCloud: "Removing this folder would also remove synced files."
        case .folderRule: "A rule in Settings → Protection keeps this item in place."
        case .containsRule: "Removing this folder would also remove an item you’ve chosen to keep."
        case .readOnlyVolume: "This disk is mounted read-only."
        case .unknown: "Cleanup keeps this item in place."
        }
    }
}
