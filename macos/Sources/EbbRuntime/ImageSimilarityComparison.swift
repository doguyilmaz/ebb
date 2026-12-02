/// A perceptual distance, never content-equality evidence or removal authority.
public struct ImageSimilarityComparison: Sendable {
    public let candidate: DuplicatePreviewRequest
    public let distance: Float
    public let pdfPageDifferences: PDFPageDifferences?
    public var largestDifferencePage: Int? { pdfPageDifferences?.largestDifferencePage }

    init(candidate: DuplicatePreviewRequest, distance: Float) {
        self.candidate = candidate
        self.distance = distance
        pdfPageDifferences = nil
    }

    init(candidate: DuplicatePreviewRequest, pdfPageDifferences: PDFPageDifferences) {
        self.candidate = candidate
        distance = pdfPageDifferences.maximum
        self.pdfPageDifferences = pdfPageDifferences
    }

    static func closestFirst(_ lhs: Self, _ rhs: Self) -> Bool {
        if lhs.distance != rhs.distance { return lhs.distance < rhs.distance }
        // Admitted PDFs have the same page count. Compare the rest of the
        // document when their largest corresponding page changes are equal.
        if let left = lhs.pdfPageDifferences, let right = rhs.pdfPageDifferences, left.total != right.total {
            return left.total < right.total
        }
        return lhs.candidate.path < rhs.candidate.path
    }
}
