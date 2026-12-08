import EbbCore
import EbbRuntime
import Foundation

@MainActor
struct ServiceSettingsService {
    let status: () async throws -> DaemonState
    let latest: () async throws -> ServiceChange?
    let read: (String) async throws -> ServiceChange?
    let pid: () async throws -> Int?
    let review: (ServiceAction) async throws -> ServiceReview
    let start: (ServiceAction, String) async throws -> ServiceChange
    let wait: () async throws -> Void
    let now: () -> Date
    static var live: Self {
        let controller = ServiceChangeController(), reader = ServiceChangeReader()
        return Self(status: { try await controller.status() }, latest: { try await reader.latest() }, read: { try await reader.read(id: $0) }, pid: { try await reader.enginePID() }, review: { try await controller.review($0) }, start: { try await controller.start($0, expectedReview: $1) }, wait: { try await Task.sleep(nanoseconds: 300_000_000) }, now: { Date() })
    }
}
