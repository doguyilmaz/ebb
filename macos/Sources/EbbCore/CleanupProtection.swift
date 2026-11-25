public enum CleanupProtection: Sendable, Equatable {
    case cloud, folderRule, containsRule, unknown

    init?(cloud: Bool, rule: String?) {
        if cloud { self = .cloud; return }
        switch rule {
        case "rule": self = .folderRule
        case "contains-rule": self = .containsRule
        case nil, "": return nil
        default: self = .unknown
        }
    }
}
