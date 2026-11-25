import EbbCore

extension CleanupProtection {
    static let symbol = "lock"

    var title: String {
        switch self {
        case .cloud: "Kept · Cloud location"
        case .folderRule: "Kept · Folder rule"
        case .containsRule: "Kept · Contains protected items"
        case .unknown: "Kept by protection"
        }
    }

    var explanation: String {
        switch self {
        case .cloud: "Cleanup keeps files in this cloud location."
        case .folderRule: "A rule in Settings → Protection keeps this item in place."
        case .containsRule: "Removing this folder would also remove an item you’ve chosen to keep."
        case .unknown: "Cleanup keeps this item in place."
        }
    }
}
