enum StoragePickerAvailability {
    case listed
    case disconnected
    case unavailable

    var title: String? {
        switch self {
        case .listed: nil
        case .disconnected: "Disconnected"
        case .unavailable: "Unavailable"
        }
    }
}
