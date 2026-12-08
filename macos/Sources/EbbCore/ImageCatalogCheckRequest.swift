public struct ImageCatalogCheckRequest: Codable, Sendable, Equatable {
    public let paths: [String]

    public init(paths: [String]) {
        self.paths = paths
    }
}
