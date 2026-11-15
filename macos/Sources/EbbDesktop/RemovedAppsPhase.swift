enum RemovedAppsPhase: Equatable {
    case off, starting, watching, stopping, needsRefresh(String), failed(String)

    var isEnabled: Bool {
        switch self { case .starting, .watching, .needsRefresh: true; default: false }
    }
    var isChanging: Bool { self == .starting || self == .stopping }
}
