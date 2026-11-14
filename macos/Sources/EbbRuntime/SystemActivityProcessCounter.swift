public struct SystemActivityProcessCounter: Sendable, Equatable {
    public let id: SystemActivityProcessID
    public let name: String
    public let cpuNanoseconds: UInt64?
    public let sampledAt: Double
    public let residentBytes: UInt64

    public init(id: SystemActivityProcessID, name: String, cpuNanoseconds: UInt64?, sampledAt: Double, residentBytes: UInt64) {
        self.id = id; self.name = name; self.cpuNanoseconds = cpuNanoseconds; self.sampledAt = sampledAt; self.residentBytes = residentBytes
    }
}
