import EbbCore
import Foundation
import Testing
@testable import EbbDesktop

@MainActor
struct CleanupAnnotationTests {
    private func fixture(_ body: (EbbStore, EbbClient, String, String) async throws -> Void) async throws {
        let oldToken = "annotation-old-" + UUID().uuidString
        let newToken = "annotation-new-" + UUID().uuidString
        await ReviewFixtureTransport.shared.register(oldToken, reviews: [], findings: CleanupWorkspaceFixture.findings().filter { !$0.ignored && $0.id != "cache-previews" })
        await ReviewFixtureTransport.shared.register(newToken, reviews: [])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        let oldSession = URLSession(configuration: configuration), newSession = URLSession(configuration: configuration)
        defer { oldSession.invalidateAndCancel(); newSession.invalidateAndCancel() }
        let old = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: oldToken, session: oldSession)
        let newer = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: newToken, session: newSession)
        let store = CleanupWorkspaceFixture.store()
        store.connection = .ready(old); store.section = .findings
        store.status = Status(version: "0.8.16", scan: ScanState(running: false), last: Meta(id: "scan", time: "2026-11-14T00:00:00Z", root: "/scan"), defaultRoot: "/scan", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        do { try await body(store, newer, oldToken, newToken) }
        catch { await ReviewFixtureTransport.shared.unregister(oldToken); await ReviewFixtureTransport.shared.unregister(newToken); throw error }
        await ReviewFixtureTransport.shared.unregister(oldToken); await ReviewFixtureTransport.shared.unregister(newToken)
    }

    @Test func oldIgnoreCompletionCannotClearNewConnectionSelectionOrReloadIt() async throws {
        try await fixture { store, newer, oldToken, newToken in
            let finding = try #require(store.findings.first)
            let gate = await ReviewFixtureTransport.shared.hold(oldToken, endpoint: "ignores")
            let task = Task { await store.ignore(finding) }
            await gate.waitUntilHeld()
            store.connection = .ready(newer)
            store.selectedFindings = [finding.id, "new-selection"]
            let revision = store.resultsRevision
            await gate.release()
            #expect(await task.value == false)
            #expect(store.selectedFindings == [finding.id, "new-selection"])
            #expect(store.resultsRevision == revision)
            #expect(await ReviewFixtureTransport.shared.reads(newToken).isEmpty)
        }
    }

    @Test func anOldFailureDoesNotOverwriteTheNewConnectionMessage() async throws {
        try await fixture { store, newer, oldToken, _ in
            let finding = try #require(store.findings.first)
            await ReviewFixtureTransport.shared.failWrites(oldToken, message: "Old connection failed")
            let gate = await ReviewFixtureTransport.shared.hold(oldToken, endpoint: "ignores")
            let task = Task { await store.ignore(finding) }
            await gate.waitUntilHeld()
            store.connection = .ready(newer); store.error = "Current connection message"
            await gate.release()
            #expect(await task.value == false)
            #expect(store.error == "Current connection message")
        }
    }

    @Test func aSuccessfulIgnoreRemovesOnlyThatSelectionAndReloadsItsPage() async throws {
        try await fixture { store, _, oldToken, _ in
            let finding = try #require(store.findings.first)
            store.selectedFindings = [finding.id, "installers"]
            #expect(await store.ignore(finding))
            #expect(store.selectedFindings == ["installers"])
            #expect(await ReviewFixtureTransport.shared.writes(oldToken) == ["ignores"])
            #expect(await ReviewFixtureTransport.shared.reads(oldToken) == ["findings"])
        }
    }
}
