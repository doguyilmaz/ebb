public struct ImageCatalogState: Codable, Sendable, Equatable {
    public let id: String
    public let path: String
    public let state: String
    public let created: String
    public let expires: String
    public let discovery: Progress?
    public let summary: ImageCandidateSummary?
    public let error: String?

    public init(id: String, path: String, state: String, created: String, expires: String, discovery: Progress? = nil, summary: ImageCandidateSummary? = nil, error: String? = nil) {
        self.id = id
        self.path = path
        self.state = state
        self.created = created
        self.expires = expires
        self.discovery = discovery
        self.summary = summary
        self.error = error
    }
}
