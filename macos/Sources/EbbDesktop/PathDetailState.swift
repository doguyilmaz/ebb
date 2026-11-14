import Combine
import EbbCore
import Foundation

@MainActor
final class PathDetailState: ObservableObject {
    @Published var phase: PathDetailPhase = .idle
    @Published var ages: PathAgePhase = .idle
    private var detailRequest = UUID()
    private var ageRequest = UUID()

    func load(client: EbbClient?, path: String) async {
        guard !Task.isCancelled else { return }
        let request = UUID()
        detailRequest = request
        ageRequest = UUID()
        ages = .idle
        guard let client else { phase = .unavailable; return }
        phase = .loading
        do {
            let value: PathExplanation = try await client.get(DiskFormat.query("/explain", ["path": path]))
            try Task.checkCancellation()
            guard detailRequest == request else { return }
            phase = .loaded(value)
        } catch {
            guard detailRequest == request else { return }
            phase = Task.isCancelled ? .idle : .failed(error.localizedDescription)
        }
    }

    func loadAges(client: EbbClient?, path: String) async {
        guard !Task.isCancelled, let client, phase.details?.item.path == path, phase.details?.item.kind == "dir" else { return }
        let request = UUID()
        ageRequest = request
        ages = .loading
        do {
            let value: AgeDistribution = try await client.get(DiskFormat.query("/ages", ["path": path]))
            try Task.checkCancellation()
            guard ageRequest == request, phase.details?.item.path == path else { return }
            ages = .loaded(value)
        } catch {
            guard ageRequest == request else { return }
            ages = Task.isCancelled ? .idle : .failed(error.localizedDescription)
        }
    }

    func cancel() { detailRequest = UUID(); ageRequest = UUID() }
}
