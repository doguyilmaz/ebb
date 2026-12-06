public struct ScanReadCoverage: Codable, Sendable, Equatable {
    public let skipped: UInt64
    public let earlier: Bool

    public init(skipped: UInt64, earlier: Bool = false) {
        self.skipped = skipped
        self.earlier = earlier
    }

    public var isLimited: Bool { skipped > 0 || earlier }
}
