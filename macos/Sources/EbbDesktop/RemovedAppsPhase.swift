enum RemovedAppsPhase: Equatable {
    case off, waiting, starting, watching, stopping, needsRefresh(String), failed(String)

    var isEnabled: Bool {
        switch self { case .watching, .needsRefresh: true; default: false }
    }
    var isChanging: Bool { self == .starting || self == .stopping }
}
