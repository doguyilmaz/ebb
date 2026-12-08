public struct ApplicationPresenceSession: Codable, Sendable, Equatable {
    public let id: String
    public let state: String
    public let created: String
    public let expires: String
    public let checked: String?
    public let locations: [String]
    public let candidates: [ApplicationPresenceCandidate]
    public let issues: [ApplicationCatalogueIssue]
    public let error: String?

    public init(id: String, state: String, created: String, expires: String, checked: String? = nil, locations: [String] = [], candidates: [ApplicationPresenceCandidate] = [], issues: [ApplicationCatalogueIssue] = [], error: String? = nil) {
        self.id = id; self.state = state; self.created = created; self.expires = expires; self.checked = checked
        self.locations = locations; self.candidates = candidates; self.issues = issues; self.error = error
    }

    private enum CodingKeys: String, CodingKey { case id, state, created, expires, checked, locations, candidates, issues, error }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id); state = try values.decode(String.self, forKey: .state)
        created = try values.decode(String.self, forKey: .created); expires = try values.decode(String.self, forKey: .expires)
        checked = try values.decodeIfPresent(String.self, forKey: .checked)
        locations = try decodeArray(String.self, from: values, forKey: .locations)
        candidates = try decodeArray(ApplicationPresenceCandidate.self, from: values, forKey: .candidates)
        issues = try decodeArray(ApplicationCatalogueIssue.self, from: values, forKey: .issues)
        error = try values.decodeIfPresent(String.self, forKey: .error)
    }
}
