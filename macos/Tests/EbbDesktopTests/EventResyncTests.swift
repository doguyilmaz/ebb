import EbbCore
import Foundation
import Testing
@testable import EbbDesktop

@MainActor
struct EventResyncTests {
    @Test func missedEventsReloadCurrentStateReviewsAndTheVisiblePage() async throws {
        for section in [SidebarSection.apps, .activity] {
            for wasRunning in [false, true] {
                try await fixture { store, client, token, _ in
                    store.section = section
                    store.progress = Progress(files: 99)
                    store.duplicates = DuplicatesState(running: wasRunning)
                    store.liveOperations.duplicates = DuplicateProgress(phase: "old", done: 9, total: 10)
                    store.pages.loadedSections = [.apps, .activity, .history]
                    let fresh = AppLibraryFixture.app(1, name: "Fresh app")
                    store.apps = [AppLibraryFixture.app(0, name: "Old app")]
                    let receipt = EbbCore.Operation(id: "fresh", planId: "fixture", path: "/owned/receipt", action: "trash", time: "", result: "done")
                    await ReviewFixtureTransport.shared.setOperations(token, operations: [receipt])
                    await ReviewFixtureTransport.shared.respondWith(token, path: "/apps", data: try JSONEncoder().encode(AppsResponse(apps: [fresh])))
                    await ReviewFixtureTransport.shared.respondWith(token, path: "/duplicates", data: try JSONEncoder().encode(DuplicatesState(running: !wasRunning)))
                    try await store.receive(EbbEvent(name: "sync.required", data: Data()), from: client)
                    await store.reviewRefreshTask?.value
                    #expect(store.progress == nil && store.liveOperations.duplicates == nil && store.duplicateRunning == !wasRunning)
                    #expect(store.reviewQueuePhase == .ready && store.error == nil)
                    #expect(!store.pages.loadedSections.contains(.history))
                    let reads = await ReviewFixtureTransport.shared.reads(token)
                    #expect(reads.contains("status") && reads.contains("reviews") && reads.contains("duplicates"))
                    if section == .apps { #expect(store.apps == [fresh] && reads.contains("apps")) }
                    else { #expect(reads.contains("ops") && store.operations == [receipt]) }
                    #expect(await ReviewFixtureTransport.shared.writes(token).isEmpty)
                }
            }
        }
    }

    @Test func retiredMarkersAndHeldResyncResponsesCannotReplaceANewerConnection() async throws {
        try await fixture { store, client, token, session in
            let newer = try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: "owned-newer", session: session)
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "status")
            let work = Task { try await store.receive(EbbEvent(name: "sync.required", data: Data()), from: client) }
            await gate.waitUntilHeld()
            store.connection = .ready(newer); store.progress = Progress(files: 42); store.error = "New connection message"
            await gate.release(); try await work.value
            let before = await ReviewFixtureTransport.shared.reads(token)
            try await store.receive(EbbEvent(name: "sync.required", data: Data()), from: client)
            #expect(store.progress?.files == 42 && store.error == "New connection message")
            #expect(await ReviewFixtureTransport.shared.reads(token) == before)
        }
    }

    private func fixture(_ body: (EbbStore, EbbClient, String, URLSession) async throws -> Void) async throws {
        let token = "resync-" + UUID().uuidString, suite = "ebb.resync-test.\(UUID().uuidString)"
        let preferences = try #require(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        let store = EbbStore(appsState: InstalledAppsState(preferences: preferences)); store.connection = .ready(client)
        store.supportsReviewLifecycle = true
        let status = Status(version: "0.8.34", scan: ScanState(running: false), last: Meta(id: "saved", time: "2026-11-15T00:00:00Z", root: "/SampleDisk"), defaultRoot: "/SampleDisk", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        store.status = status
        await ReviewFixtureTransport.shared.respondWith(token, path: "/status", data: try JSONEncoder().encode(status))
        do { try await body(store, client, token, session) }
        catch { await store.stop(); await ReviewFixtureTransport.shared.unregister(token); throw error }
        await store.stop(); await ReviewFixtureTransport.shared.unregister(token)
    }
}
