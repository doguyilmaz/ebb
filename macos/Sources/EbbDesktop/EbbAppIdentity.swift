import Foundation

enum EbbAppIdentity {
    static let release = "com.doguyilmaz.ebb"
    private static let development = release + ".desktop"

    static func isDesktopApp(_ identifier: String?) -> Bool {
        guard let identifier else { return false }
        return identifier == release || identifier == development || identifier.hasPrefix(development + ".")
    }

    // Run before SwiftUI reads AppStorage. Leave the preview domain intact and
    // never inherit approvals, watched locations or background behavior.
    @MainActor static func importPreferencesIfNeeded(
        for identifier: String?, defaults: UserDefaults = .standard, source: String = development
    ) {
        let marker = "migration.desktopPreferences.v1"
        guard identifier == release, !defaults.bool(forKey: marker) else { return }
        let previous = defaults.persistentDomain(forName: source) ?? [:]
        for (key, value) in previous where defaults.object(forKey: key) == nil {
            switch key {
            case "appearance", "explore.mode", "apps.layout", "apps.sort", "brew.preferredInstallation":
                if let text = value as? String { defaults.set(text, forKey: key) }
            case "showMenuBar", "explore.unique", "explore.age", "sources.packages", "duplicates.comparison":
                if let flag = value as? Bool { defaults.set(flag, forKey: key) }
            case "explore.fileMinimum":
                if let size = value as? Int, [1, 100, 1000].contains(size) { defaults.set(size, forKey: key) }
            case "explore.fileAge":
                if let days = value as? Int, [0, 182, 365, 730].contains(days) { defaults.set(days, forKey: key) }
            case "duplicates.minimum":
                if let size = value as? Int, DuplicateSearchSelection.minimumOptions.contains(size) {
                    defaults.set(size, forKey: key)
                }
            default:
                continue
            }
        }
        defaults.set(true, forKey: marker)
    }
}
