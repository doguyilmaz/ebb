enum SavedLocationIssue: Equatable {
    case unmounted(String)
    case searchFolderUnmounted(String)
    case checking(String)
    case unverified(String)
    case unavailable(String)
    case changed(String)
    case diagnosed(String, ScanLocationFailure)

    init?(root: String, checkCode: String?) {
        switch checkCode {
        case "scan-location-changed": self = .changed(root)
        case "scan-location-unavailable": self = .unavailable(root)
        default:
            guard let failure = ScanLocationFailure(code: checkCode) else { return nil }
            self = .diagnosed(root, failure)
        }
    }

    var root: String {
        switch self {
        case .unmounted(let root), .searchFolderUnmounted(let root), .checking(let root), .unverified(let root),
             .unavailable(let root), .changed(let root), .diagnosed(let root, _): root
        }
    }

    var title: String {
        switch self {
        case .unmounted: "Scan location disconnected"
        case .searchFolderUnmounted: "Search folder disconnected"
        case .checking: "Checking scan location"
        case .unverified: "Couldn’t verify the scan location"
        case .unavailable: "Scan location unavailable"
        case .changed: "Scan location changed"
        case .diagnosed(_, let failure): failure.title
        }
    }

    var failure: ScanLocationFailure? {
        if case .diagnosed(_, let failure) = self { return failure }
        return nil
    }

    var recoveryAdvice: String? {
        if case .searchFolderUnmounted = self { return "Reconnect the disk and choose the folder again to prepare a new review." }
        if case .checking = self { return "Wait for ebb to verify the original location." }
        if case .unverified = self { return "Check the connection to the original location again." }
        switch failure {
        case .onlineOnly: return "Download this folder in Finder, then check its connection."
        case .identityUnavailable: return "Reconnect the original disk and check its connection, or choose another location."
        case .accessDenied: return failure?.advice
        case .remounted: return failure?.advice
        case nil: return nil
        }
    }

    var canRecheck: Bool {
        switch self {
        case .unmounted, .unavailable, .unverified: true
        case .diagnosed(_, let failure): failure != .remounted
        case .checking, .changed, .searchFolderUnmounted: false
        }
    }

    var cleanupRecoveryAdvice: String {
        if failure == .accessDenied { return "Restore access in Finder or macOS settings, then check the connection." }
        if let recoveryAdvice { return recoveryAdvice }
        switch self {
        case .unmounted: return "Reconnect the original disk, then check its connection."
        case .unavailable: return "Open the original location in Finder, then check its connection."
        default: return "Choose a location and scan again before preparing a review."
        }
    }

    var isChecking: Bool {
        if case .checking = self { return true }
        return false
    }
}
