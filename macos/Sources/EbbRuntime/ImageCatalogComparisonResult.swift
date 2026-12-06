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
    package let positionsByPath: [String: Int]

    init(id: String, summary: ImageCandidateSummary, expires: Date, completedAt: Date,
         catalogSkipped: [ImageCandidateSkip], comparison: ImageSimilarityReport) {
        self.id = id
        self.summary = summary
        self.expires = expires
        self.completedAt = completedAt
        self.catalogSkipped = catalogSkipped
        self.comparison = comparison
        positionsByPath = Dictionary(comparison.ranked.enumerated().lazy.map { ($0.element.candidate.path, $0.offset) },
                                     uniquingKeysWith: { _, _ in -1 })
    }

    package func containsPreviewSource(_ request: DuplicatePreviewRequest) -> Bool {
        let source = request.selectingPage(1).selectingResolution(.thumbnail)
        if source == comparison.reference { return true }
        guard let index = positionsByPath[source.path] else { return false }
        // Catalog validation guarantees unique paths. Preserve exact membership
        // even if an internally constructed result contains the same path twice.
        if index < 0 { return comparison.ranked.contains { $0.candidate == source } }
        return comparison.ranked[index].candidate == source
    }

    package func comparison(forCandidate path: String) -> ImageSimilarityComparison? {
        guard let index = positionsByPath[path], index >= 0 else { return nil }
        return comparison.ranked[index]
    }
}
