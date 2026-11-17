public struct ImageCatalogRequest: Codable, Sendable, Equatable {
    public let id: String
    public let path: String

    public init(id: String, path: String) {
        self.id = id
        self.path = path
    }
}
