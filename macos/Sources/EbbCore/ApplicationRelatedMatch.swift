public struct ApplicationRelatedMatch: Codable, Sendable, Equatable {
    public let name: String
    public let path: String
    public let bundleId: String
    public let kind: String

    public init(name: String, path: String, bundleId: String, kind: String) {
        self.name = name
        self.path = path
        self.bundleId = bundleId
        self.kind = kind
    }
}
