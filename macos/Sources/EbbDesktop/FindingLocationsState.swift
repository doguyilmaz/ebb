import Combine
import EbbCore
import Foundation

@MainActor
final class FindingLocationsState: ObservableObject {
    @Published private(set) var phase: FindingLocationsPhase = .loading([])
    private(set) var currentRequest: FindingLocationsRequest?
    var findingID: String? { currentRequest?.findingID }
    private var lastRequest: FindingLocationsRequest?
    private var generation = UUID()
    private let read: @Sendable (FindingLocationsRequest) async throws -> [Target]

    init(index: FindingLocationsIndex = FindingLocationsIndex()) { read = { try await index.prepare($0) } }
    init(read: @escaping @Sendable (FindingLocationsRequest) async throws -> [Target]) { self.read = read }

    func load(_ request: FindingLocationsRequest) async {
        guard !Task.isCancelled else { return }
        if lastRequest == request, case .ready = phase { return }
        let id = UUID()
        generation = id
        let previous = findingID == request.findingID ? phase.rows : []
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
