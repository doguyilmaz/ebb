import EbbCore
import Foundation
@testable import EbbRuntime

actor ImageSearchComparisonProbe {
    private var held: CheckedContinuation<Void, Never>?
    private var observers: [CheckedContinuation<Void, Never>] = []
    private var hold = false
    private var entered = false
    private var fail = false
    func holdNext() { hold = true; entered = false }
    func failNext() { fail = true }
    func release() { held?.resume(); held = nil }
    func waitForComparison() async {
        if entered { return }
        await withCheckedContinuation { observers.append($0) }
    }
    func compare(_ state: ImageCatalogState, _ request: ImageCatalogRequest, _ reference: String, _ client: any ImageCatalogClient, _ progress: @Sendable (ImageCatalogComparisonProgress) async -> Void) async throws -> ImageCatalogComparisonResult {
        entered = true
        observers.forEach { $0.resume() }; observers.removeAll()
        if hold { hold = false; await withCheckedContinuation { held = $0 } }
        // Deliberately report late progress/result even if the task was cancelled.
        await progress(.comparing(completed: 1, total: 1))
        if fail { fail = false; throw ImageCatalogComparisonError.changed }
        return .init(id: request.id, summary: state.summary!, expires: Date().addingTimeInterval(300), completedAt: Date(), catalogSkipped: [],
                     comparison: .init(reference: .init(path: reference, logicalBytes: 10, modified: 1, resultTime: state.summary!.time), visionRevision: 2, ranked: [], skipped: []))
    }
}
