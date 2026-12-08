public struct SystemActivityProcess: Sendable, Equatable, Identifiable {
    public let id: SystemActivityProcessID
    public let name: String
    public let cpuPercent: Double?
    public let residentBytes: UInt64

    public init(id: SystemActivityProcessID, name: String, cpuPercent: Double?, residentBytes: UInt64) {
        self.id = id; self.name = name; self.cpuPercent = cpuPercent; self.residentBytes = residentBytes
    }
}
