import EbbCore
import Foundation
import Combine

/// Only capacity views observe these readings; the chart/workspace does not
/// republish or rebuild its geometry for the existing connection heartbeat.
@MainActor
final class DiskCapacityState: ObservableObject {
    @Published private(set) var reading: VolumeCapacity?
    private var request = UUID()

    func invalidate() {
        request = UUID()
        if reading != nil { reading = nil }
    }

    func current(for snapshot: Meta) -> VolumeCapacity? {
        reading.flatMap { $0.matches(snapshot) ? $0 : nil }
    }

    func refresh(snapshot: Meta, read: () async throws -> VolumeCapacity) async {
        guard !Task.isCancelled else { return }
        let ticket = UUID(); request = ticket
        do {
            let value = try await read()
            guard !Task.isCancelled, ticket == request else { return }
            guard value.matches(snapshot), let checkedAt = DiskFormat.parsedDate(value.checkedAt), checkedAt.timeIntervalSince1970 > 0 else {
                reading = nil
                return
            }
            if reading != value { reading = value }
        } catch {
            if !Task.isCancelled, ticket == request { reading = nil }
        }
    }
}
