public struct DaemonState: Decodable, Sendable, Equatable {
    public let supported: Bool
    public let installed: Bool
    public let running: Bool
    public let waiting: Bool
    public let paused: Bool?
    public let started: String
    public let lastWorkAt: String
    public let error: String
    public let log: String
    public let version: String?
    public let capabilities: [String]?
    public let change: ServiceChange?
    public init(supported: Bool, installed: Bool, running: Bool, waiting: Bool = false, paused: Bool? = nil, started: String = "", lastWorkAt: String = "", error: String = "", log: String = "", version: String? = nil, capabilities: [String]? = nil, change: ServiceChange? = nil) {
        self.supported = supported; self.installed = installed; self.running = running; self.waiting = waiting; self.paused = paused
        self.started = started; self.lastWorkAt = lastWorkAt; self.error = error; self.log = log; self.version = version; self.capabilities = capabilities; self.change = change
    }
}
