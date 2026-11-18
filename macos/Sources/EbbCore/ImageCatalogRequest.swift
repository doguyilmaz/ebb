public struct ImageCatalogRequest: Codable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable {
        case pdf
    }

    public let id: String
    public let path: String
    public let kind: Kind?

    public init(id: String, path: String, kind: Kind? = nil) {
        self.id = id
        self.path = path
        self.kind = kind
    }
}
