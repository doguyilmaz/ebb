import EbbCore
import EbbRuntime
import Foundation
import Testing
@testable import EbbDesktop

@MainActor
struct ServiceChangeMonitorTests {
    @Test func pausedServiceDecodesAlongsideOlderStatusRecords() throws {
        let fields = #""supported":true,"installed":true,"running":false,"waiting":false,"started":"","lastWorkAt":"","error":"","log":"""#
        let old = try JSONDecoder().decode(DaemonState.self, from: Data("{\(fields)}".utf8))
        let paused = try JSONDecoder().decode(DaemonState.self, from: Data("{\(fields),\"paused\":true}".utf8))
        #expect(old.paused == nil)
        #expect(paused.paused == true)
        #expect(ServiceChange(id: "fixture", action: "stop", phase: "complete").summary == "Background service paused.")
    }

    @Test func aNewerLocalJournalReplacesTheOldMonitorWithoutAFalseTimeout() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-service-monitor-\(UUID().uuidString)")
        let directory = root.appendingPathComponent(".local/state/ebb")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let newer = ServiceChange(id: "new-change", action: "restart", phase: "verifying")
        try JSONSerialization.data(withJSONObject: ["id": newer.id, "action": newer.action, "phase": newer.phase]).write(to: directory.appendingPathComponent("service-change.json"))
        let reader = ServiceChangeReader(environment: ["EBB_HOME": root.path, "EBB_SANDBOX": "1", "EBB_PORT": "47439"])
        var time = Date(timeIntervalSince1970: 1000), waits = 0, observed: [ServiceChange] = []
        let service = ServiceSettingsService(status: { .init(supported: true, installed: true, running: true) }, latest: { try await reader.latest() }, read: { try await reader.read(id: $0) }, pid: { nil }, review: { _ in throw EbbClientError.invalidResponse }, start: { _, _ in throw EbbClientError.invalidResponse }, wait: { waits += 1; time = time.addingTimeInterval(100) }, now: { time })
        let outcome = try await ServiceChangeMonitor(service: service).follow(.init(id: "old-change", action: "restart", phase: "queued")) { observed.append($0) }
        #expect(outcome == .superseded(newer))
        #expect(observed == [newer])
        #expect(waits == 0)
    }
    @Test func currentProgressCompletesAndMismatchedReadsAreRefused() async throws {
        let queued = ServiceChange(id: "owned", action: "restart", phase: "queued")
        let verifying = ServiceChange(id: queued.id, action: queued.action, phase: "verifying")
        let complete = ServiceChange(id: queued.id, action: queued.action, phase: "complete")
        var reads = 0, observed: [ServiceChange] = []
        let service = ServiceSettingsService(status: { .init(supported: true, installed: true, running: true) }, latest: { Issue.record("current progress read latest unnecessarily"); return nil }, read: { _ in reads += 1; return reads == 1 ? verifying : complete }, pid: { nil }, review: { _ in throw EbbClientError.invalidResponse }, start: { _, _ in throw EbbClientError.invalidResponse }, wait: {}, now: { Date() })
        let outcome = try await ServiceChangeMonitor(service: service).follow(queued) { observed.append($0) }
        #expect(outcome == .finished(complete) && observed == [verifying, complete])
        let mismatched = ServiceSettingsService(status: service.status, latest: service.latest, read: { _ in .init(id: "wrong", action: "restart", phase: "complete") }, pid: service.pid, review: service.review, start: service.start, wait: service.wait, now: service.now)
        do { _ = try await ServiceChangeMonitor(service: mismatched).follow(queued) { _ in Issue.record("mismatched change published") }; Issue.record("mismatched read accepted") }
        catch EbbClientError.invalidResponse {}
    }
    @Test func cancelledReadersCannotPublishLateProgress() async throws {
        let gate = ReviewResponseGate(endpoint: "read")
        let queued = ServiceChange(id: "owned", action: "restart", phase: "queued")
        var observed: [ServiceChange] = []
        let service = ServiceSettingsService(status: { .init(supported: true, installed: true, running: true) }, latest: { Issue.record("cancelled reader queried latest"); return nil }, read: { _ in await gate.pause("read"); return queued }, pid: { nil }, review: { _ in throw EbbClientError.invalidResponse }, start: { _, _ in throw EbbClientError.invalidResponse }, wait: {}, now: { Date() })
        let task = Task { try await ServiceChangeMonitor(service: service).follow(queued) { observed.append($0) } }
        await gate.waitUntilHeld(); task.cancel(); await gate.release()
        do { _ = try await task.value; Issue.record("cancelled progress completed") } catch is CancellationError {}
        #expect(observed.isEmpty)
    }
}
