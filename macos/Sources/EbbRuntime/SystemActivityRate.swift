public struct SystemActivityRate: Sendable, Equatable {
    public let read: Double
    public let write: Double

    public init(read: Double, write: Double) { self.read = read; self.write = write }
}
