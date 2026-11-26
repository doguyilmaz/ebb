import EbbRuntime
import Foundation

struct ImageCandidateProjection {
    let id = UUID()
    let resultID: String
    let folder: String
    let referencePath: String
    let query: String
    let rows: [ImageSimilarityComparison]
    private let indicesByPath: [String: Int]

    init(result: ImageCatalogComparisonResult, query: String) {
        resultID = result.id
        folder = result.summary.root
        referencePath = result.comparison.reference.path
        self.query = query
        let ranked = result.comparison.ranked
        rows = query.isEmpty ? ranked : ranked.filter { $0.candidate.path.localizedStandardContains(query) }
        indicesByPath = Dictionary(rows.enumerated().lazy.map { ($0.element.candidate.path, $0.offset) },
                                   uniquingKeysWith: { first, _ in first })
    }

    func index(for path: String) -> Int? { indicesByPath[path] }

    func selectedIndex(for path: String?) -> Int? {
        guard !rows.isEmpty else { return nil }
        return path.flatMap(index(for:)) ?? rows.startIndex
    }
}
