public struct ApplicationPresenceCandidate: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let application: ApplicationMetadata
    public let detected: String
    public let checked: String
    public let expires: String
    public let state: String
    public let reason: String

    public init(id: String, application: ApplicationMetadata, detected: String, checked: String, expires: String, state: String, reason: String) {
        self.id = id; self.application = application; self.detected = detected; self.checked = checked
        self.expires = expires; self.state = state; self.reason = reason
    }
}
