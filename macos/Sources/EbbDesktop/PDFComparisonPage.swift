import EbbRuntime

struct PDFComparisonPage: Equatable {
    let number: Int
    private let resultID: String
    private let folder: String
    private let reference: DuplicatePreviewRequest
    private let pageCount: Int

    init?(_ number: Int, in result: ImageCatalogComparisonResult) {
        guard let count = result.comparison.pdfPageCount, number > 0, number <= count else { return nil }
        self.number = number
        resultID = result.id
        folder = result.summary.root
        reference = result.comparison.reference
        pageCount = count
    }

    func matches(_ result: ImageCatalogComparisonResult) -> Bool {
        let incoming = result.comparison.reference
        guard result.summary.root == folder, incoming.path == reference.path,
              result.comparison.pdfPageCount == pageCount else { return false }
        if result.id == resultID { return incoming == reference }
        // A new catalog can renew the verification time for the same document.
        return reference.stamp != nil && reference.stamp == incoming.stamp
    }
}
