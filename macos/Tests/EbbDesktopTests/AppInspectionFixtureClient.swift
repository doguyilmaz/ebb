import EbbCore
import Foundation
@testable import EbbDesktop

actor AppInspectionFixtureClient: AppInspectionClient {
    private var requests: [ApplicationInspectionRequest] = []
    private var cancelled: Set<String> = []
    private var startObservers: [(Int, CheckedContinuation<Void, Never>)] = []
    private var cancelObservers: [(Int, CheckedContinuation<Void, Never>)] = []
    private var heldStart: CheckedContinuation<Void, Never>?
    private var heldCancellation: CheckedContinuation<Void, Never>?
    private var holdsCancellation = false
    private var refusesCancellation = false
    private var cancellationReply: ApplicationInspection?
    private var heldWaits: [String: CheckedContinuation<ApplicationInspection, Never>] = [:]
    private var holdFirst: Bool
    private var holdWaits = false
    private var startFailure: String?
    private var reportOverride: ApplicationInspectionReport?
    private let cancelGone: Bool

    init(holdFirstStart: Bool = false, startFailure: String? = nil, report: ApplicationInspectionReport? = nil, cancelGone: Bool = false) { holdFirst = holdFirstStart; self.startFailure = startFailure; reportOverride = report; self.cancelGone = cancelGone }
    func startedRequests() -> [ApplicationInspectionRequest] { requests }
    func setStartFailure(_ message: String?) { startFailure = message }
    func setReport(_ report: ApplicationInspectionReport) { reportOverride = report }
    func waitForStarts(_ count: Int) async {
        if requests.count >= count { return }
        await withCheckedContinuation { startObservers.append((count, $0)) }
    }
    func waitForCancellations(_ count: Int) async {
        if cancelled.count >= count { return }
        await withCheckedContinuation { cancelObservers.append((count, $0)) }
    }
    func releaseStart() { heldStart?.resume(); heldStart = nil }
    func holdCancellation(refusing: Bool) { holdsCancellation = true; refusesCancellation = refusing }
    func releaseCancellation() { heldCancellation?.resume(); heldCancellation = nil }
    func allowCancellation() { refusesCancellation = false }
    func replyToCancellation(_ value: ApplicationInspection?) { cancellationReply = value }
    func holdNextWaits() { holdWaits = true }
    func releaseWaits() {
        holdWaits = false
        let waiting = heldWaits; heldWaits = [:]
        for (id, continuation) in waiting { continuation.resume(returning: result(id: id, state: "ready")) }
    }
    func startApplicationInspection(_ request: ApplicationInspectionRequest) async throws -> ApplicationInspection {
        requests.append(request)
        let observers = startObservers.filter { requests.count >= $0.0 }
        startObservers.removeAll { requests.count >= $0.0 }; observers.forEach { $0.1.resume() }
        if let startFailure { throw EbbClientError.http(status: 503, message: startFailure, code: "fixture-failure") }
        if holdFirst && requests.count == 1 { await withCheckedContinuation { heldStart = $0 } }
        return result(id: request.id, state: "running")
    }
    func waitForApplicationInspection(id: String) async throws -> ApplicationInspection {
        if cancelled.contains(id) { return result(id: id, state: "cancelled") }
        if holdWaits { return await withCheckedContinuation { heldWaits[id] = $0 } }
        return result(id: id, state: "ready")
    }
    func cancelApplicationInspection(id: String) async throws -> ApplicationInspection {
        cancelled.insert(id)
        heldWaits.removeValue(forKey: id)?.resume(returning: result(id: id, state: "cancelled"))
        let observers = cancelObservers.filter { cancelled.count >= $0.0 }
        cancelObservers.removeAll { cancelled.count >= $0.0 }; observers.forEach { $0.1.resume() }
        if holdsCancellation {
            holdsCancellation = false
            await withCheckedContinuation { heldCancellation = $0 }
        }
        if refusesCancellation { throw URLError(.networkConnectionLost) }
        if cancelGone { throw EbbClientError.http(status: 410, message: "Observation owner retired", code: "app-inspection-expired") }
        if let cancellationReply { return cancellationReply }
        return result(id: id, state: "cancelled")
    }
    private func result(id: String, state: String) -> ApplicationInspection {
        let path = requests.first { $0.id == id }?.path ?? reportOverride?.application.path ?? "/Applications/Unknown.app"
        let app = ApplicationMetadata(name: "Archive Studio — customer workspace 東京", bundleId: "com.example.Studio", version: "2.3.1", path: path, systemProtected: false)
        let report = reportOverride ?? ApplicationInspectionReport(application: app, locations: [
            ApplicationInspectionLocation(path: path, role: "application", state: "measured", bytes: 734_003_200, alloc: 734_003_200, observationRevision: "bundle"),
            ApplicationInspectionLocation(path: "/Users/sample/Library/Caches/com.example.Studio", relation: "identifier", role: "data", state: "measured", bytes: 0, alloc: 0, observationRevision: "cache"),
            ApplicationInspectionLocation(path: "/Users/sample/Library/Group Containers/group.com.example.Studio", relation: "identifier", shared: true, keptBecause: "Shared with other apps and extensions.", role: "data", state: "kept")
        ], complete: true)
        let expires = Date().addingTimeInterval(300).ISO8601Format().replacingOccurrences(of: "Z", with: ".123456789Z")
        return ApplicationInspection(id: id, path: path, state: state, created: Date().ISO8601Format(), expires: expires, checkedAt: state == "ready" ? Date().ISO8601Format() : nil, report: state == "ready" ? report : nil)
    }
}
