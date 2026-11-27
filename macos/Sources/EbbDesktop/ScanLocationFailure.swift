enum ScanLocationFailure: String {
    case onlineOnly = "scan-location-online-only"
    case identityUnavailable = "scan-location-identity-unavailable"

    init?(code: String?) {
        guard let code else { return nil }
        self.init(rawValue: code)
    }

    var title: String {
        switch self {
        case .onlineOnly: "Folder is online only"
        case .identityUnavailable: "Disk identity unavailable"
        }
    }

    var advice: String {
        switch self {
        case .onlineOnly: "Download this folder in Finder, then choose it again."
        case .identityUnavailable: "This disk didn’t provide a verifiable identity. Choose another location."
        }
    }
}
