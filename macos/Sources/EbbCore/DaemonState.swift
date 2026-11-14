public struct DaemonState: Decodable, Sendable, Equatable {
    public let supported: Bool
    public let installed: Bool
    public let running: Bool
    public let waiting: Bool
    public let started: String
    public let lastWorkAt: String
    public let error: String
    public let log: String
    public let version: String?
    public let capabilities: [String]?
    public let change: ServiceChange?
}
