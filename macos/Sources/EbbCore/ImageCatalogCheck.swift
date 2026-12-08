public struct ImageCatalogCheck: Codable, Sendable, Equatable {
    public let id: String
    public let root: String
    public let time: String
    public let expires: String
    public let candidates: [ImageCandidate]

    public init(id: String, root: String, time: String, expires: String, candidates: [ImageCandidate]) {
        self.id = id
        self.root = root
        self.time = time
        self.expires = expires
        self.candidates = candidates
    }
}
