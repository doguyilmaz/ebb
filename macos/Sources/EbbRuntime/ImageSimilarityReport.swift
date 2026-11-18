/// Distances are comparable only within the same analysis method and input policy.
/// No threshold, confidence percentage, duplicate group or cleanup target is implied.
public struct ImageSimilarityReport: Sendable {
    public let reference: DuplicatePreviewRequest
    public let visionRevision: Int
    public let ranked: [ImageSimilarityComparison]
    public let skipped: [ImageSimilaritySkip]
    public let pdfPageCount: Int?

    init(reference: DuplicatePreviewRequest, visionRevision: Int, ranked: [ImageSimilarityComparison],
         skipped: [ImageSimilaritySkip], pdfPageCount: Int? = nil) {
        self.reference = reference
        self.visionRevision = visionRevision
        self.ranked = ranked
        self.skipped = skipped
        self.pdfPageCount = pdfPageCount
    }
}
