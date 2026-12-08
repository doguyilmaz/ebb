/// Visual distances for corresponding rendered pages, in document order.
public struct PDFPageDifferences: Sendable {
    public let scores: [Float]
    public let largestDifferencePage: Int?
    let maximum: Float
    let total: Double

    init?(_ scores: [Float]) {
        guard (1...PDFSimilarityAnalyzer.maximumPages).contains(scores.count),
              scores.allSatisfy({ $0.isFinite && (0...1).contains($0) }),
              let maximum = scores.max() else { return nil }
        self.scores = scores
        self.maximum = maximum
        total = scores.reduce(0) { $0 + Double($1) }
        largestDifferencePage = maximum > 0 ? scores.firstIndex(of: maximum).map { $0 + 1 } : nil
    }
}
