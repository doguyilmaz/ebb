public enum MaintenanceTask: Sendable {
    case finderPreviews

    var commands: [MaintenanceCommand] {
        switch self {
        case .finderPreviews:
            [MaintenanceCommand(executable: "/usr/bin/qlmanage", arguments: ["-r", "cache"]),
             MaintenanceCommand(executable: "/usr/bin/qlmanage", arguments: ["-r"])]
        }
    }
}
