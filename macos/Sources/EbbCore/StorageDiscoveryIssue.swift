public struct StorageDiscoveryIssue: Decodable, Sendable, Equatable {
    public let path: String
    public let reason: String
}
