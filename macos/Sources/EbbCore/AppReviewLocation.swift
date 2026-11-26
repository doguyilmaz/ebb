public struct AppReviewLocation: Codable, Sendable, Equatable {
    public let path: String
    public let reason: String
    public let disposition: String?

    public init(path: String, reason: String, disposition: String? = nil) {
        self.path = path
        self.reason = reason
        self.disposition = disposition
    }
}
