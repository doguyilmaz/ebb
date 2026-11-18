public struct ApplicationLaunchAgentReference: Codable, Sendable, Equatable {
    public let label: String?
    public let target: String?
    public let targetKind: String?
    public let match: String
    public let observedAt: String?
    public let registration: String?
    public let conflictPath: String?
    public let scope: String?

    public init(label: String? = nil, target: String? = nil, targetKind: String? = nil, match: String, observedAt: String? = nil,
                registration: String? = nil, conflictPath: String? = nil, scope: String? = nil) {
        self.label = label
        self.target = target
        self.targetKind = targetKind
        self.match = match
        self.observedAt = observedAt
        self.registration = registration
        self.conflictPath = conflictPath
        self.scope = scope
    }
}
