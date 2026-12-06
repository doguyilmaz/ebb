public struct ServiceReview: Codable, Sendable, Equatable {
    public let action: String
    public let available: Bool
    public let reason: String?
    public let message: String
    public let detail: String?
    public let currentVersion: String?
    public let candidateVersion: String?
    public let token: String?
    public init(action: String, available: Bool, reason: String? = nil, message: String, detail: String? = nil, currentVersion: String? = nil, candidateVersion: String? = nil, token: String? = nil) {
        self.action = action; self.available = available; self.reason = reason; self.message = message; self.detail = detail
        self.currentVersion = currentVersion; self.candidateVersion = candidateVersion; self.token = token
    }
}
