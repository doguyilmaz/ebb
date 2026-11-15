import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

actor AppPresenceFixtureClient: AppPresenceClient {
    private let initialCandidates: [ApplicationPresenceCandidate]
    private var candidates: [ApplicationPresenceCandidate]
    private var heldStarts: [CheckedContinuation<Void, Never>] = []
    private var heldReads: [CheckedContinuation<Void, Never>] = []
    private var holdFirstStart: Bool
    private var holdReads = false
    private var stopFails = false
    private var partial = false
    private var busyReads = 0
    private var busyStarts = 0
    private var expired = false
    private var locations = ["/owned/Applications"]
    private var calls: [String: Int] = [:]
    private var expectations: [String: [(Int, XCTestExpectation)]] = [:]
    private var activeReads = 0
    private var maximumReads = 0
    private var startedRequests: [ApplicationPresenceRequest] = []
    private var stoppedIDs: [String] = []

    init(initialCandidates: [ApplicationPresenceCandidate] = [], holdFirstStart: Bool = false) {
        self.initialCandidates = initialCandidates; candidates = initialCandidates; self.holdFirstStart = holdFirstStart
    }
    static func candidate(_ index: Int = 1, name: String = "Archive Studio — customer workspace 東京") -> ApplicationPresenceCandidate {
        let id = String(format: "%032x", index)
        let app = ApplicationMetadata(name: name, bundleId: "org.example.NativeObservation\(index)", version: "1.2.3", path: "/owned/Applications/Studio-\(index).app", systemProtected: false)
        return ApplicationPresenceCandidate(id: id, application: app, detected: Date().addingTimeInterval(-120).ISO8601Format(), checked: Date().ISO8601Format(), expires: Date().addingTimeInterval(1800).ISO8601Format(), state: "missing", reason: "Not in the checked locations; it may have moved elsewhere.")
    }
    func expect(_ event: String, count: Int = 1, _ expectation: XCTestExpectation) {
        if calls[event, default: 0] >= count { expectation.fulfill() }
        else { expectations[event, default: []].append((count, expectation)) }
    }
    func counts() -> [String: Int] { calls }
    func ids() -> (started: [String], stopped: [String]) { (startedRequests.map(\.id), stoppedIDs) }
    func requests() -> [ApplicationPresenceRequest] { startedRequests }
    func maxConcurrentReads() -> Int { maximumReads }
    func setCandidates(_ value: [ApplicationPresenceCandidate]) { candidates = value }
    func setPartial(_ value: Bool) { partial = value }
    func setBusyReads(_ count: Int) { busyReads = count }
    func setBusyStarts(_ count: Int) { busyStarts = count }
    func setExpired(_ value: Bool) { expired = value }
    func setLocations(_ paths: [String]) { locations = paths }
    func setStopFailure(_ value: Bool) { stopFails = value }
    func holdRefreshes() { holdReads = true }
    func releaseStarts() { let values = heldStarts; heldStarts = []; values.forEach { $0.resume() } }
    func releaseReads() { holdReads = false; let values = heldReads; heldReads = []; values.forEach { $0.resume() } }
    func releaseAll() { releaseStarts(); releaseReads(); stopFails = false }

    func startApplicationPresence(_ request: ApplicationPresenceRequest) async throws -> ApplicationPresenceSession {
        beginRead(); defer { activeReads -= 1 }
        startedRequests.append(request); record("start")
        if holdFirstStart && startedRequests.count == 1 { await withCheckedContinuation { heldStarts.append($0) } }
        if busyStarts > 0 { busyStarts -= 1; throw EbbClientError.http(status: 409, message: "Owned foreground task", code: "operation-busy") }
        return snapshot(request.id, candidates: initialCandidates)
    }
    func refreshApplicationPresence(id: String) async throws -> ApplicationPresenceSession {
        beginRead(); defer { activeReads -= 1 }
        record("refresh")
        if expired { throw EbbClientError.http(status: 410, message: "Owned watch expired", code: "app-observation-expired") }
        if busyReads > 0 { busyReads -= 1; throw EbbClientError.http(status: 409, message: "Owned foreground task", code: "operation-busy") }
        let value = snapshot(id, candidates: candidates)
        if holdReads { await withCheckedContinuation { heldReads.append($0) } }
        return value
    }
    func keepApplicationPresenceAlive(id: String) async throws -> ApplicationPresenceSession {
        beginRead(); defer { activeReads -= 1 }; record("keepalive")
        return snapshot(id, candidates: candidates)
    }
    func dismissApplicationPresence(id: String, candidate: String) async throws -> ApplicationPresenceSession {
        beginRead(); defer { activeReads -= 1 }; record("dismiss")
        candidates.removeAll { $0.id == candidate }
        return snapshot(id, candidates: candidates)
    }
    func stopApplicationPresence(id: String) async throws {
        stoppedIDs.append(id); record("stop")
        if stopFails { throw EbbClientError.transport(URLError(.cannotConnectToHost)) }
    }
    private func snapshot(_ id: String, candidates: [ApplicationPresenceCandidate]) -> ApplicationPresenceSession {
        ApplicationPresenceSession(id: id, state: partial ? "needs-refresh" : "watching", created: Date().ISO8601Format(), expires: Date().addingTimeInterval(1800).ISO8601Format(), checked: Date().ISO8601Format(), locations: locations, candidates: candidates, issues: partial ? [ApplicationCatalogueIssue(path: "/owned/unavailable", message: "Owned parent unavailable")] : [], error: partial ? "Some locations could not be checked." : nil)
    }
    private func beginRead() { activeReads += 1; maximumReads = max(maximumReads, activeReads) }
    private func record(_ name: String) {
        calls[name, default: 0] += 1
        let ready = expectations[name, default: []].filter { calls[name, default: 0] >= $0.0 }
        expectations[name]?.removeAll { calls[name, default: 0] >= $0.0 }
        ready.forEach { $0.1.fulfill() }
    }
}
