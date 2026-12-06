public struct SystemActivityNetworkCounter: Sendable, Equatable {
    public let id: String
    public let name: String
    public let counters: SystemActivityIOCounters

    public init(id: String, name: String, counters: SystemActivityIOCounters) {
        self.id = id; self.name = name; self.counters = counters
    }
}
