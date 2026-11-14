import EbbCore
import Foundation

@MainActor
struct ServiceChangeMonitor {
    let service: ServiceSettingsService
    func follow(_ queued: ServiceChange, update: (ServiceChange) -> Void) async throws -> ServiceChangeObservation {
        let deadline = service.now().addingTimeInterval(70)
        while service.now() < deadline {
            try Task.checkCancellation()
            let current = try await service.read(queued.id)
            try Task.checkCancellation()
            if let change = current {
                guard change.id == queued.id else { throw EbbClientError.invalidResponse }
                update(change)
                if change.isFinished { return .finished(change) }
            } else if let latest = try await service.latest() {
                try Task.checkCancellation()
                if !latest.id.isEmpty && latest.id != queued.id {
                    update(latest)
                    return .superseded(latest)
                }
            }
            try await service.wait()
        }
        return .timedOut
    }
}
