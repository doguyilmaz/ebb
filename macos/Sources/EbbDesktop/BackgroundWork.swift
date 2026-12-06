enum BackgroundWork: Equatable {
    case checking, preparing, pausing(String), resuming(String), stopping
    var title: String {
        switch self {
        case .checking: "Checking this helper…"
        case .preparing: "Preparing the helper review…"
        case .pausing(let name): "Pausing \(name)…"
        case .resuming(let name): "Resuming \(name)…"
        case .stopping: "Stopping the request…"
        }
    }
    var isReadOnly: Bool { self == .checking || self == .preparing }
}
