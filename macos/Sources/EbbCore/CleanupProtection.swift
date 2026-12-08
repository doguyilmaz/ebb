public enum CleanupProtection: Sendable, Equatable {
    case recordedEntry(String)
    case onlineOnly, cloud, containsCloud, folderRule, containsRule, topLevelFolder, readOnlyVolume, unknown

    init?(cloud: Bool, rule: String?, readOnlyVolume: Bool = false) {
        if readOnlyVolume || rule == "read-only" { self = .readOnlyVolume; return }
        if cloud { self = .cloud; return }
        switch rule {
        case "cloud": self = .cloud
        case "contains-cloud": self = .containsCloud
        case "rule": self = .folderRule
        case "contains-rule": self = .containsRule
        case "top-level": self = .topLevelFolder
        case nil, "": return nil
        default: self = .unknown
        }
    }
}
