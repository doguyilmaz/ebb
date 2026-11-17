/// Distances are comparable only within the same Vision revision and input policy.
/// No threshold, confidence percentage, duplicate group or cleanup target is implied.
public struct ImageSimilarityReport: Sendable {
    public let reference: DuplicatePreviewRequest
    public let visionRevision: Int
    public let ranked: [ImageSimilarityComparison]
    public let skipped: [ImageSimilaritySkip]
}
