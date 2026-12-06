public struct StorageSelection: Decodable, Sendable, Equatable {
    public let path: String
    public let identity: String
    public let objectIdentity: String?
    public let readable: Bool?
}
