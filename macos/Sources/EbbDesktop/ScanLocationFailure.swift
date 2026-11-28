enum ScanLocationFailure: String {
    case onlineOnly = "scan-location-online-only"
    case identityUnavailable = "scan-location-identity-unavailable"
    case accessDenied = "scan-location-access-denied"
    case remounted = "scan-location-remounted"

    init?(code: String?) {
        guard let code else { return nil }
        self.init(rawValue: code)
    }

    var title: String {
        switch self {
        case .onlineOnly: "Folder is online only"
        case .identityUnavailable: "Disk identity unavailable"
        case .accessDenied: "Location access needed"
        case .remounted: "Location reconnected"
        }
    }

    var advice: String {
        switch self {
        case .onlineOnly: "Download this folder in Finder, then choose it again."
        case .identityUnavailable: "This disk didn’t provide a verifiable identity. Choose another location."
        case .accessDenied: "Check access to this location in Finder or macOS settings, then try again."
        case .remounted: "Scan this location again to use its current files. Your saved scan is available in the meantime."
        }
    }
}
