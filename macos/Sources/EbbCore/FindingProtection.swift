public struct FindingProtection: Codable, Sendable, Equatable {
    public let keptLocations: Int
    public let reviewBytes: UInt64

    public init(keptLocations: Int, reviewBytes: UInt64) {
        self.keptLocations = keptLocations
        self.reviewBytes = reviewBytes
    }
}
