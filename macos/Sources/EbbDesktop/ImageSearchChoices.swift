import Combine
import EbbRuntime

@MainActor
final class ImageSearchChoices: ObservableObject {
    @Published var folder: String?
    @Published var reference: String?
    @Published var choosing = false
    @Published private(set) var needsFolderReselection = false
    @Published var selectedPath: String?
    @Published var filter = ""
    @Published var expanded = false
    @Published private var readingPage: PDFComparisonPage?
    let previews = DuplicatePreviewCache()
    private var projected: ImageCandidateProjection?

    func chooseFolder(_ path: String) {
        folder = path
        if let reference { self.reference = DuplicateSearchScope.pathInScan(reference, root: path) }
        needsFolderReselection = false
    }

    func volumeUnmounted(at mount: String) {
        guard !needsFolderReselection, let folder, DuplicateSearchScope.contains(folder, in: mount) else { return }
        needsFolderReselection = true
        reference = nil
    }

    func projection(for result: ImageCatalogComparisonResult) -> ImageCandidateProjection {
        if let projected, projected.resultID == result.id, projected.query == filter { return projected }
        let projection = ImageCandidateProjection(result: result, query: filter)
        projected = projection
        return projection
    }

    func comparedCandidate(in result: ImageCatalogComparisonResult) -> ImageSimilarityComparison? {
        selectedPath.flatMap(result.comparison(forCandidate:)) ?? result.comparison.ranked.first
    }

    func stepCandidate(forward: Bool, in projection: ImageCandidateProjection, result: ImageCatalogComparisonResult) {
        guard projection.resultID == result.id, let path = comparedCandidate(in: result)?.candidate.path,
              let index = projection.index(for: path) else { return }
        selectCandidate(at: index + (forward ? 1 : -1), in: projection)
    }

    func showComparedCandidate(in projection: ImageCandidateProjection, result: ImageCatalogComparisonResult) {
        guard projected?.id == projection.id, projection.resultID == result.id, projection.query == filter,
              let path = comparedCandidate(in: result)?.candidate.path, projection.index(for: path) == nil else { return }
        filter = ""
        expanded = false
    }

    func selectCandidate(at index: Int, in projection: ImageCandidateProjection) {
        guard projected?.id == projection.id, projection.query == filter, projection.rows.indices.contains(index) else { return }
        selectedPath = projection.rows[index].candidate.path
    }

    func pdfPage(in result: ImageCatalogComparisonResult) -> Int {
        guard let readingPage, readingPage.matches(result) else { return 1 }
        return readingPage.number
    }

    func selectPDFPage(_ number: Int, in result: ImageCatalogComparisonResult) {
        guard projected?.resultID == result.id, let page = PDFComparisonPage(number, in: result),
              readingPage != page else { return }
        readingPage = page
    }

    func reconcilePDFPage(in result: ImageCatalogComparisonResult) {
        if let readingPage, !readingPage.matches(result) { self.readingPage = nil }
    }

    func resetInspection() {
        selectedPath = nil; readingPage = nil
        previews.clear()
    }

    func reset() {
        folder = nil; reference = nil; choosing = false; filter = ""; expanded = false
        needsFolderReselection = false
        resetInspection()
        projected = nil
    }
}
