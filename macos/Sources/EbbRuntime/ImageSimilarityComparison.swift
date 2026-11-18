/// A perceptual distance, never content-equality evidence or removal authority.
public struct ImageSimilarityComparison: Sendable {
    public let candidate: DuplicatePreviewRequest
    public let distance: Float
    public let largestDifferencePage: Int?

    init(candidate: DuplicatePreviewRequest, distance: Float, largestDifferencePage: Int? = nil) {
        self.candidate = candidate
        self.distance = distance
        self.largestDifferencePage = largestDifferencePage
    }
}
