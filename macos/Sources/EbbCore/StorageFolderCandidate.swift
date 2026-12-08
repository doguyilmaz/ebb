public struct StorageFolderCandidate: Decodable, Sendable, Equatable {
    public let name: String
    public let path: String
    public let origin: String
    public let state: String
    public let reason: String?
    public let observation: StorageFolderObservation?
    public let cleanupProtected: Bool?
}
