enum FirstScanLocation: Equatable {
    case unverified(String)
    case verified(path: String, identity: String)

    var path: String {
        switch self {
        case .unverified(let path), .verified(let path, _): path
        }
    }
}
