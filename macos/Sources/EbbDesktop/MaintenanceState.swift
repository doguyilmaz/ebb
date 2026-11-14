import EbbRuntime
import Foundation
import SwiftUI

@MainActor
final class MaintenanceState: ObservableObject {
    @Published private(set) var phase: MaintenancePhase = .idle
    private var active: Task<MaintenancePhase, Never>?
    private let operation: @Sendable (MaintenanceTask) async throws -> Void

    init(service: MaintenanceService = MaintenanceService()) {
        operation = { try await service.run($0) }
    }

    init(operation: @escaping @Sendable (MaintenanceTask) async throws -> Void) { self.operation = operation }

    deinit { active?.cancel() }

    func run() async {
        guard active == nil else { return }
        phase = .running
        let operation = operation
        let task = Task<MaintenancePhase, Never> {
            do {
                try Task.checkCancellation()
                try await operation(.finderPreviews)
                return .completed(Date())
            } catch is CancellationError { return .stopped }
            catch { return .failed(error.localizedDescription) }
        }
        active = task
        phase = await task.value
        active = nil
    }

    func requestStop() {
        guard let active else { return }
        phase = .stopping
        active.cancel()
    }

    func stop() async {
        let task = active
        requestStop()
        _ = await task?.value
    }
}
