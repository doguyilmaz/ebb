public enum BackgroundItemStatus: Sendable, Equatable {
    case targetFound, targetUnavailable, unverified, unreadable
    public var title: String {
        switch self {
        case .targetFound: "File found"
        case .targetUnavailable: "File unavailable"
        case .unverified: "Not verified"
        case .unreadable: "Could not read"
        }
    }
    public var needsReview: Bool { self == .targetUnavailable || self == .unreadable }
}
