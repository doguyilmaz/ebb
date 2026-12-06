import Dispatch
import Foundation

/// Readability on the owned child's output wakes discovery. The payload has
/// no role in verifying the server, and is never read by the launcher.
@MainActor
final class EngineLaunchSignal {
    private let source: DispatchSourceRead
    private(set) var observed = false
    private var waiters: [UUID: Task<Void, Never>] = [:]

    init(reader: FileHandle) {
        let source = DispatchSource.makeReadSource(fileDescriptor: reader.fileDescriptor, queue: .main)
        self.source = source
        source.setEventHandler { [weak self, weak source] in
            source?.cancel()
            DispatchQueue.main.async { [weak self] in self?.receive() }
        }
        // Keep the descriptor valid until Dispatch has removed the source.
        source.setCancelHandler { withExtendedLifetime(reader) {} }
        source.activate()
    }

    func pause(nanoseconds: UInt64, after observedAtRead: Bool) async throws {
        try Task.checkCancellation()
        if observed != observedAtRead { return }
        if observed {
            try await Task.sleep(nanoseconds: nanoseconds)
            return
        }
        let id = UUID()
        let sleeper = Task<Void, Never> { try? await Task.sleep(nanoseconds: nanoseconds) }
        waiters[id] = sleeper
        defer { waiters.removeValue(forKey: id) }
        await withTaskCancellationHandler {
            await sleeper.value
        } onCancel: {
            sleeper.cancel()
        }
        try Task.checkCancellation()
    }

    func stop() {
        source.cancel()
        receive()
    }

    private func receive() {
        guard !observed else { return }
        observed = true
        waiters.values.forEach { $0.cancel() }
    }

    deinit { source.cancel() }
}
