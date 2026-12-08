@testable import EbbRuntime

actor ImageCatalogAnalysisProbe {
    private(set) var batches: [[DuplicatePreviewRequest]] = []
    private(set) var progress: [ImageCatalogComparisonProgress] = []
    func record(_ value: ImageCatalogComparisonProgress) { progress.append(value) }
    func analyze(_ reference: DuplicatePreviewRequest, _ candidates: [DuplicatePreviewRequest], _ progress: @Sendable (ImageSimilarityProgress) async -> Void) async throws -> ImageSimilarityReport {
        batches.append([reference] + candidates)
        await progress(.init(completed: 0, total: candidates.count + 1))
        await progress(.init(completed: candidates.count + 1, total: candidates.count + 1))
        return .init(reference: reference, visionRevision: 2, ranked: candidates.reversed().map { .init(candidate: $0, distance: 0.5) }, skipped: [])
    }
}
