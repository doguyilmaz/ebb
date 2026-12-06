public struct SystemActivityIOCounters: Sendable, Equatable {
    public let read: UInt64
    public let write: UInt64

    public init(read: UInt64, write: UInt64) { self.read = read; self.write = write }

    func rate(since previous: Self, elapsed: Double) -> SystemActivityRate? {
        guard elapsed > 0, elapsed <= 10, read >= previous.read, write >= previous.write else { return nil }
        return SystemActivityRate(read: Double(read - previous.read) / elapsed, write: Double(write - previous.write) / elapsed)
    }
}
