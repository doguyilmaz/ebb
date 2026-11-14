public enum MaintenanceTask: Sendable, Equatable {
    case finderPreviews
    case spotlightFolder(SpotlightFolder)

    public var kind: MaintenanceKind {
        switch self {case .finderPreviews:.finderPreviews;case .spotlightFolder:.spotlightSearch}
    }
    var commands: [MaintenanceCommand] {
        switch self {
        case .finderPreviews:
            [MaintenanceCommand(executable:"/usr/bin/qlmanage",arguments:["-r","cache"]),
             MaintenanceCommand(executable:"/usr/bin/qlmanage",arguments:["-r"])]
        case .spotlightFolder(let folder):
            [MaintenanceCommand(executable:"/usr/bin/mdimport",arguments:["-i",folder.url.path],timeoutSeconds:120)]
        }
    }
}
