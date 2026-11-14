import EbbCore
import Foundation
import Testing
@testable import EbbDesktop

@MainActor
struct RestoreConnectionTests {
    private func fixture(_ body: (EbbStore, EbbClient, String, String) async throws -> Void) async throws {
        let oldToken = "restore-old-" + UUID().uuidString, newToken = "restore-new-" + UUID().uuidString
        await ReviewFixtureTransport.shared.register(oldToken, reviews: []); await ReviewFixtureTransport.shared.register(newToken, reviews: [])
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let old = try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: oldToken, session: session)
        let newer = try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: newToken, session: session)
        let store = EbbStore(); store.connection = .ready(old); store.section = .activity; store.supportsReviewLifecycle = true
        do { try await body(store, newer, oldToken, newToken) }
        catch { await ReviewFixtureTransport.shared.unregister(oldToken); await ReviewFixtureTransport.shared.unregister(newToken); throw error }
        await ReviewFixtureTransport.shared.unregister(oldToken); await ReviewFixtureTransport.shared.unregister(newToken)
    }
    private var operation: EbbCore.Operation { .init(id: "receipt", planId: "plan", path: "/SampleDisk/Archive", action: "trash", time: "2026-11-14T10:00:00Z", result: "done", trashUrl: "/SampleDisk/.Trash/Archive", trashIdentity: "fixture") }

    @Test func oldRestoreSuccessCannotInvalidateOrRefreshTheNewConnection() async throws {
        try await fixture { store, newer, token, newToken in
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "undo")
            let task = Task { await store.undo(operation) }
            await gate.waitUntilHeld(); store.connection = .ready(newer)
            let revision = store.resultsRevision
            await gate.release(); await task.value
            #expect(store.resultsRevision == revision)
            #expect(await ReviewFixtureTransport.shared.reads(newToken).isEmpty)
        }
    }
    @Test func anOldRestoreFailureCannotOverwriteTheCurrentMessage() async throws {
        try await fixture { store, newer, token, _ in
            await ReviewFixtureTransport.shared.failWrites(token, message: "Old restore failed")
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "undo")
            let task = Task { await store.undo(operation) }
            await gate.waitUntilHeld(); store.connection = .ready(newer); store.error = "Current message"
            await gate.release(); await task.value
            #expect(store.error == "Current message")
        }
    }
    @Test func aSameClientRestoreStillRefreshesTheCurrentPage() async throws {
        try await fixture { store, _, token, _ in
            let revision = store.resultsRevision
            await store.undo(operation)
            #expect(store.resultsRevision > revision)
            #expect(await ReviewFixtureTransport.shared.writes(token) == ["undo"])
            #expect(await ReviewFixtureTransport.shared.reads(token).contains("ops"))
            #expect(store.error == nil && store.busyAction == nil)
        }
    }
    @Test func anOldCompletionCannotClearANewerRestoreBusyState() async throws {
        try await fixture { store, newer, token, newToken in
            let oldGate = await ReviewFixtureTransport.shared.hold(token, endpoint: "undo")
            let newGate = await ReviewFixtureTransport.shared.hold(newToken, endpoint: "undo")
            let old = Task { await store.undo(operation) }
            await oldGate.waitUntilHeld(); store.connection = .ready(newer); store.busyAction = nil
            let current = Task { await store.undo(operation) }
            await newGate.waitUntilHeld(); await oldGate.release(); await old.value
            #expect(store.busyAction == "Restoring files…")
            await newGate.release(); await current.value
            #expect(store.busyAction == nil)
        }
    }
    @Test func cancellationDoesNotPublishARefreshOrError() async throws {
        try await fixture { store, _, token, _ in
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "undo")
            let task = Task { await store.undo(operation) }
            await gate.waitUntilHeld(); let revision = store.resultsRevision
            task.cancel(); await gate.release(); await task.value
            #expect(store.resultsRevision == revision)
            #expect(store.error == nil && store.busyAction == nil)
        }
    }
}
