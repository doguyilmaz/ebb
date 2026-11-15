public struct ApplicationPresenceSelection: Codable, Sendable, Equatable {
    public let session: String
    public let candidate: String

    public init(session: String, candidate: String) {
        self.session = session; self.candidate = candidate
    }
}
