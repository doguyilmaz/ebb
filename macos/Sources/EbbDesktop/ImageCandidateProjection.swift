import EbbRuntime
import Foundation

struct ImageCandidateProjection {
    let id = UUID()
    let resultID: String
    let folder: String
    let referencePath: String
    let query: String
    let rows: [ImageSimilarityComparison]
    let totalCount: Int
    private let rankedIndices: [String: Int]
    private let indicesByPath: [String: Int]

    init(result: ImageCatalogComparisonResult, query: String) {
        resultID = result.id
        folder = result.summary.root
        referencePath = result.comparison.reference.path
        self.query = query
        let ranked = result.comparison.ranked
        totalCount = ranked.count
        rankedIndices = result.positionsByPath
        if query.isEmpty {
            rows = ranked
            indicesByPath = rankedIndices
        } else {
            rows = ranked.filter { $0.candidate.path.localizedStandardContains(query) }
            indicesByPath = Dictionary(rows.enumerated().lazy.map { ($0.element.candidate.path, $0.offset) },
                                       uniquingKeysWith: { first, _ in first })
        }
    }

    func index(for path: String) -> Int? {
        guard let index = indicesByPath[path], index >= 0 else { return nil }
        return index
    }

    func rank(at row: Int) -> Int? {
        guard rows.indices.contains(row) else { return nil }
        if query.isEmpty { return row + 1 }
        guard let index = rankedIndices[rows[row].candidate.path], index >= 0 else { return nil }
        return index + 1
    }
}
