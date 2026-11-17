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
    private var resultID: String?
    private var query = ""
    private var projected: [ImageSimilarityComparison] = []

    func rows(_ result: ImageCatalogComparisonResult?) -> [ImageSimilarityComparison] {
        guard resultID != result?.id || query != filter else { return projected }
        resultID = result?.id; query = filter
        projected = result?.comparison.ranked.filter { filter.isEmpty || $0.candidate.path.localizedStandardContains(filter) } ?? []
        return projected
    }

    func reset() {
        folder = nil; reference = nil; choosing = false; selectedPath = nil; filter = ""; expanded = false
        previews.clear(); resultID = nil; query = ""; projected = []
    }
}
