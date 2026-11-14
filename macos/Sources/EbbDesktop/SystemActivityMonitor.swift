import Combine
import EbbRuntime
import Foundation

@MainActor
final class SystemActivityMonitor: ObservableObject {
    @Published private(set) var latest: SystemActivitySnapshot?
    @Published private(set) var history = SystemActivityHistory()
    @Published private(set) var phase: SystemActivityPhase = .loading
    private let read: @Sendable (Bool) async throws -> SystemActivitySnapshot
    private let wait: @Sendable () async throws -> Void
    private var request = UUID()

    init(reader: SystemActivityReader = SystemActivityReader()) {
        read = { try await reader.sample(reset: $0) }
        wait = { try await Task.sleep(nanoseconds: 2_000_000_000) }
    }

    init(read: @escaping @Sendable (Bool) async throws -> SystemActivitySnapshot, wait: @escaping @Sendable () async throws -> Void) {
        self.read = read; self.wait = wait
    }

    func observe() async {
        let id = UUID()
        request = id
        phase = .loading
        var first = true
        defer {
            if request == id, phase == .live || phase == .loading { phase = .paused }
        }
        do {
            while !Task.isCancelled {
                let snapshot = try await read(first)
                try Task.checkCancellation()
                guard request == id else { return }
                guard snapshot.uptime.isFinite else { throw SystemActivityReadError.invalidSample }
                guard snapshot.hasReadings else { throw SystemActivityReadError.unavailable }
                first = false
                latest = snapshot
                history.append(SystemActivityPoint(snapshot))
                phase = .live
                try await wait()
            }
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled, request == id { phase = .unavailable(error.localizedDescription) }
        }
    }

    func suspend() { request = UUID(); phase = .paused }
}
