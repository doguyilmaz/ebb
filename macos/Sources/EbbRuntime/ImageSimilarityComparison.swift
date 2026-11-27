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
}
