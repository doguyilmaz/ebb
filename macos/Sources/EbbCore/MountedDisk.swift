public struct MountedDisk: Decodable, Sendable, Equatable, Identifiable {
    public var id: String { path }
    public let name: String
    public let path: String
    public let capacity: UInt64
    public let free: UInt64
    public let boot: Bool
    public let readOnly: Bool
    public let network: Bool
    public let fs: String
    public let scanIdentity: String?
}
