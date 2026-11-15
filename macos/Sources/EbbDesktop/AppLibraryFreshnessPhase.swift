enum AppLibraryFreshnessPhase: Equatable {
    case off, watching, refreshing, needsRefresh(String, String)
    var message: String {
        switch self {
        case .off: "Use Refresh to read the application locations again."
        case .watching: "Updates automatically while this page is open."
        case .refreshing: "Checking application locations…"
        case .needsRefresh(let message, _): message
        }
    }
    var needsAttention: Bool { if case .needsRefresh = self { true } else { false } }
    var details: String? { if case .needsRefresh(_, let details) = self { details } else { nil } }
}
