import Combine
import EbbCore
import Foundation

@MainActor
final class FindingLocationsState: ObservableObject {
    struct Options: Equatable {
        var scope: FindingLocationsScope = .all
        var query = ""
        var byName = false
    }

    @MainActor struct Presentation {
        var options = Options()
        let viewport = FindingLocationViewport()
    }

    @Published var presentation = Presentation()
    @Published private(set) var phase: FindingLocationsPhase = .loading([])
    private(set) var currentRequest: FindingLocationsRequest?
    private var lastRequest: FindingLocationsRequest?
    private var generation = UUID()
    private let read: @Sendable (FindingLocationsRequest) async throws -> [Target]

    init(index: FindingLocationsIndex = FindingLocationsIndex()) { read = { try await index.prepare($0) } }
    init(read: @escaping @Sendable (FindingLocationsRequest) async throws -> [Target]) { self.read = read }

    var findingID: String? { currentRequest?.findingID }

    func display(for request: FindingLocationsRequest) -> FindingLocationsPhase {
        currentRequest == request ? phase : .loading(retainedRows(for: request))
    }

    private func retainedRows(for request: FindingLocationsRequest) -> [Target] {
        guard let currentRequest, currentRequest.findingID == request.findingID,
              currentRequest.scope == request.scope, currentRequest.targets == request.targets else { return [] }
        return phase.rows
    }

    func load(_ request: FindingLocationsRequest) async {
        guard !Task.isCancelled else { return }
        if lastRequest == request, case .ready = phase { return }
        let id = UUID()
        generation = id
        let previous = retainedRows(for: request)
        currentRequest = request
        phase = .loading(previous)
        do {
            let rows = try await read(request)
            try Task.checkCancellation()
            guard generation == id else { return }
            lastRequest = request
            phase = .ready(rows)
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled, generation == id { phase = .failed(previous, error.localizedDescription) }
        }
    }
}
