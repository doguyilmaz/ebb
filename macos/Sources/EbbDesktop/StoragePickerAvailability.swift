enum StoragePickerAvailability: Equatable {
    case listed
    case disconnected
    case missing
    case unavailable
    case diagnosed(ScanLocationFailure)

    var title: String? {
        switch self {
        case .listed: nil
        case .disconnected: "Disconnected"
        case .missing: "Location no longer listed"
        case .unavailable: "Unavailable"
        case .diagnosed(let failure): failure.title
        }
    }

    var offersRefresh: Bool {
        switch self {
        case .missing, .unavailable, .diagnosed: true
        case .listed, .disconnected: false
        }
    }
}
