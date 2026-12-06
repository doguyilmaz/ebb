import EbbCore
import Foundation
import Testing
@testable import EbbDesktop

@MainActor
struct RestoreAttentionTests {
    private var original: EbbCore.Operation { .init(id: "file", planId: "plan", path: "/SampleDisk/File", action: "trash", time: "2026-11-14T12:00:00Z", bytes: 42, result: "done") }
    private var result: RestoreResult { .init(operation: .init(id: "undo-file", planId: "plan", path: "/SampleDisk/File", action: "undo", time: "2026-11-14T12:01:00Z", bytes: 42, result: "done", logError: "fixture receipt failure"), receiptSaved: false) }
    private func fixture(_ body: (EbbStore, EbbClient, String) async throws -> Void) async throws {
        let token = "restore-attention-" + UUID().uuidString
        await ReviewFixtureTransport.shared.register(token, reviews: [], restore: result)
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        let store = EbbStore(); store.connection = .ready(client); store.supportsReviewLifecycle = true; store.section = .activity
        do { try await body(store, client, token) }
        catch { await ReviewFixtureTransport.shared.unregister(token); throw error }
        await ReviewFixtureTransport.shared.unregister(token)
    }
    @Test func completedRestoreWithAttentionRefreshesAndKeepsItsNotice() async throws {
        try await fixture { store, _, _ in
            await store.undo(original)
            #expect(store.error == nil && store.busyAction == nil)
            #expect(store.currentRestoreNotice?.result == result)
            #expect(store.operations.first?.id == "undo-file")
            #expect(store.operations.first?.logError != nil)
        }
    }
    @Test func oldAttentionCannotReplaceTheNewConnectionsNotice() async throws {
        try await fixture { store, _, token in
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "undo")
            let task = Task { await store.undo(original) }
            await gate.waitUntilHeld()
            let newer = try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: "new-fixture")
            store.connection = .ready(newer)
            let current = RestoreNotice(client: newer, result: result)
            store.restoreNotice = current; store.showRestoreNotice = true
            await gate.release(); await task.value
            #expect(store.currentRestoreNotice?.id == current.id)
            #expect(store.showRestoreNotice)
        }
    }
    @Test func aNoticeDoesNotFollowAnotherClient() async throws {
        try await fixture { store, client, _ in
            store.restoreNotice = RestoreNotice(client: client, result: result)
            #expect(store.currentRestoreNotice != nil)
            store.connection = .opening
            #expect(store.currentRestoreNotice == nil)
        }
    }
    @Test func aNoticeDoesNotRetainADisconnectedClient() throws {
        var client: EbbClient? = try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: "release-fixture")
        let notice = RestoreNotice(client: client, result: result)
        #expect(notice.client != nil)
        client = nil
        #expect(notice.client == nil)
    }
}
