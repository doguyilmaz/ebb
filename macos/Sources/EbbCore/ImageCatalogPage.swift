public struct ImageCatalogPage: Codable, Sendable, Equatable {
    public let id: String
    public let expires: String
    public let page: ImageCandidatePage

    public init(id: String, expires: String, page: ImageCandidatePage) {
        self.id = id
        self.expires = expires
        self.page = page
    }
}
