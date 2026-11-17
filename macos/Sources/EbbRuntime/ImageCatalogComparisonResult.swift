import EbbCore
import Foundation

/// Display-only visual evidence. This type cannot form an exact-copy removal plan.
public struct ImageCatalogComparisonResult: Sendable {
    public let id: String
    public let summary: ImageCandidateSummary
    public let expires: Date
    public let completedAt: Date
    public let catalogSkipped: [ImageCandidateSkip]
    public let comparison: ImageSimilarityReport
}
