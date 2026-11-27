public struct AppReviewLocation: Codable, Sendable, Equatable {
    public let path: String
    public let reason: String
    public let disposition: String?
    public let otherApplication: ApplicationRelatedMatch?
    public let launchAgent: ApplicationLaunchAgentReference?

    public init(path: String, reason: String, disposition: String? = nil,
                otherApplication: ApplicationRelatedMatch? = nil, launchAgent: ApplicationLaunchAgentReference? = nil) {
        self.path = path
        self.reason = reason
        self.disposition = disposition
        self.otherApplication = otherApplication
        self.launchAgent = launchAgent
    }
}
