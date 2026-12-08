import EbbCore
import EbbRuntime
import SwiftUI

@MainActor
final class ApplicationArchitectureState: ObservableObject {
    @Published private(set) var phase: ApplicationArchitecturePhase
    private var owner: UUID?
    private let read: @Sendable (ApplicationMetadata) async throws -> ApplicationArchitectureReport

    init(phase: ApplicationArchitecturePhase = .idle, read: (@Sendable (ApplicationMetadata) async throws -> ApplicationArchitectureReport)? = nil) {
        let reader = ApplicationArchitectureReader()
        self.phase = phase; self.read = read ?? { app in try await reader.read(app) }
    }
    func load(_ app: ApplicationMetadata) async {
        guard !Task.isCancelled else { return }
        let request = UUID(); owner = request; phase = .reading
        do {
            let report = try await read(app)
            guard owner == request else { return }
            try Task.checkCancellation()
            phase = .ready(report)
        } catch {
            guard owner == request else { return }
            phase = Task.isCancelled ? .idle : .unavailable
        }
    }
}
