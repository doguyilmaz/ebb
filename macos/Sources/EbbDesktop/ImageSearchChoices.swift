import Combine
import EbbRuntime

@MainActor
final class ImageSearchChoices: ObservableObject {
    @Published var folder: String?
    @Published var reference: String?
    @Published var choosing = false
    @Published var selectedPath: String?
    @Published var filter = ""
    @Published var expanded = false
    let previews = DuplicatePreviewCache()
    private var projected: ImageCandidateProjection?

    func projection(for result: ImageCatalogComparisonResult) -> ImageCandidateProjection {
        if let projected, projected.resultID == result.id, projected.query == filter { return projected }
        let projection = ImageCandidateProjection(result: result, query: filter)
        projected = projection
        return projection
    }

    func stepCandidate(forward: Bool, in projection: ImageCandidateProjection) {
        guard let index = projection.selectedIndex(for: selectedPath) else { return }
        selectCandidate(at: index + (forward ? 1 : -1), in: projection)
    }

    func selectCandidate(at index: Int, in projection: ImageCandidateProjection) {
        guard projected?.id == projection.id, projection.query == filter, projection.rows.indices.contains(index) else { return }
        selectedPath = projection.rows[index].candidate.path
    }

    func reset() {
        folder = nil; reference = nil; choosing = false; selectedPath = nil; filter = ""; expanded = false
        previews.clear(); projected = nil
    }
}
