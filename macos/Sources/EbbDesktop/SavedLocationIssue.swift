enum SavedLocationIssue: Equatable {
    case unmounted(String)
    case searchFolderUnmounted(String)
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
        case .unmounted(let root), .searchFolderUnmounted(let root), .unavailable(let root), .changed(let root), .diagnosed(let root, _): root
        }
    }

    var title: String {
        switch self {
        case .unmounted: "Scan location disconnected"
        case .searchFolderUnmounted: "Search folder disconnected"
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
        switch failure {
        case .onlineOnly: return "Download this folder in Finder, then check its connection."
        case .identityUnavailable: return "Reconnect the original disk and check its connection, or choose another location."
        case nil: return nil
        }
    }

    var canRecheck: Bool {
        switch self {
        case .unmounted, .unavailable, .diagnosed: true
        case .changed, .searchFolderUnmounted: false
        }
    }
}
