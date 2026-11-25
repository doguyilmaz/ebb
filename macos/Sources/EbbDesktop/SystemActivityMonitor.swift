import Combine
import EbbRuntime
import Foundation

@MainActor
final class SystemActivityMonitor: ObservableObject {
    @Published private(set) var reading = SystemActivityReading()
    var latest: SystemActivitySnapshot? { reading.latest }
    var history: SystemActivityHistory { reading.history }
    var phase: SystemActivityPhase { reading.phase }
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
        guard !Task.isCancelled else { return }
        let id = UUID()
        request = id
        setPhase(.loading)
        var first = true
        defer {
            if request == id, phase == .live || phase == .loading { setPhase(.paused) }
        }
        do {
            while !Task.isCancelled {
                let snapshot = try await read(first)
                try Task.checkCancellation()
                guard request == id else { return }
                guard snapshot.uptime.isFinite else { throw SystemActivityReadError.invalidSample }
                guard snapshot.hasReadings else { throw SystemActivityReadError.unavailable }
                var nextHistory = history
                nextHistory.append(SystemActivityPoint(snapshot, startsSession: first))
                first = false
                reading = SystemActivityReading(latest: snapshot, history: nextHistory, phase: .live)
                try await wait()
            }
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled, request == id { setPhase(.unavailable(error.localizedDescription)) }
        }
    }

    func suspend() { request = UUID(); setPhase(.paused) }

    private func setPhase(_ phase: SystemActivityPhase) {
        if reading.phase != phase { reading.phase = phase }
    }
}
