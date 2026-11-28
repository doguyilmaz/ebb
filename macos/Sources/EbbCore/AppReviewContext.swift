/// A recorded relationship for presentation. It grants no removal authority.
public struct AppReviewContext: Codable, Sendable, Equatable {
    public let name: String
    public let role: String
    public let relation: String?
    public let identifier: String?
    public let browser: String?
    public let program: String?
    public let serviceLabel: String?

    public init(name: String, role: String, relation: String? = nil, identifier: String? = nil, browser: String? = nil,
                program: String? = nil, serviceLabel: String? = nil) {
        self.name = name
        self.role = role
        self.relation = relation
        self.identifier = identifier
        self.browser = browser
        self.program = program
        self.serviceLabel = serviceLabel
    }
}
