public struct ImageSimilarityProgress: Sendable, Equatable {
    /// Includes the reference and skipped candidates; counts attempted images, not successful matches.
    public let completed: Int
    public let total: Int
}
