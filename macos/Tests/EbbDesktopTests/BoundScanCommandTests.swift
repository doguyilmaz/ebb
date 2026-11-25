import EbbCore
import Foundation
import Testing
@testable import EbbDesktop

@MainActor
struct BoundScanCommandTests {
    private func fixture(_ body: (EbbStore, EbbClient, String) async throws -> Void) async throws {
        let token = "bound-command-" + UUID().uuidString
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        let store = EbbStore(); store.connection = .ready(client)
        store.status = Status(version: "0.8.96", scan: ScanState(running: false), last: Meta(id: "saved", time: "", root: "/chosen", rootIdentity: "saved-identity"), defaultRoot: "/chosen", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        do { try await body(store, client, token) }
        catch { await store.stop(); await ReviewFixtureTransport.shared.unregister(token); throw error }
        await store.stop(); await ReviewFixtureTransport.shared.unregister(token)
    }

    @Test func boundScansAndRescansUseOnlyTheDedicatedRouteWithTheChosenIdentity() async throws {
        for (supplied, supportsChanges) in [(false, false), (true, false), (false, true), (true, true)] {
            try await fixture { store, _, token in
                if supportsChanges { store.engineCapabilities.insert("bound-scan-update-v1") }
                await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/scans", status: 409, data: Data(#"{"error":"fixture busy","code":"operation-busy"}"#.utf8))
                await store.scan(full: false, expectedRootIdentity: supplied ? "chosen-identity" : nil)
                let writes = await ReviewFixtureTransport.shared.requests(token).filter { $0.method == "POST" }
                #expect(writes.count == 1)
                let request = try #require(writes.first)
                #expect(request.path == "/api/v1/storage/scans")
                let body = try JSONDecoder().decode(ScanRequest.self, from: request.body)
                #expect(body.root == "/chosen" && body.full == !supportsChanges)
                #expect(body.expectedRootIdentity == (supplied ? "chosen-identity" : "saved-identity"))
                #expect(store.busyAction == nil && store.error == nil)
            }
        }
    }

    @Test func differentRootsNeverInheritThePreviousRootIdentity() async throws {
        try await fixture { store, _, token in
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/scans", status: 409, data: Data(#"{"error":"fixture busy","code":"operation-busy"}"#.utf8))
            await store.scan(root: "/different", full: false)
            let requests = await ReviewFixtureTransport.shared.requests(token)
            let request = try #require(requests.first)
            #expect(request.path == "/api/v1/scans")
            let body = try JSONDecoder().decode(ScanRequest.self, from: request.body)
            #expect(body.root == "/different" && !body.full && body.expectedRootIdentity == nil)
        }
    }

    @Test func unavailableBoundRouteDoesNotDowngradeOrReplacePreviousResults() async throws {
        for status in [404, 405] {
            try await fixture { store, _, token in
                let previous = store.status?.last
                await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/scans", status: status, data: Data(#"{"error":"unsupported"}"#.utf8))
                await store.scan()
                let requests = await ReviewFixtureTransport.shared.requests(token)
                #expect(requests.map(\.path) == ["/api/v1/storage/scans"])
                #expect(store.status?.last == previous)
                #expect(store.error?.contains("Update the background service") == true)
                #expect(store.busyAction == nil && store.liveScan.command == .idle)
            }
        }
    }

    @Test func customFolderCapturesBeforeScanningAndNeverAcceptsMismatchedCapture() async throws {
        for matches in [true, false] {
            try await fixture { store, _, token in
                await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", data: try JSONSerialization.data(withJSONObject: ["path": matches ? "/custom" : "/wrong", "identity": "custom-identity"]))
                await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/scans", status: 409, data: Data(#"{"error":"fixture busy","code":"operation-busy"}"#.utf8))
                await store.scan(root: "/custom", bindChosenLocation: true)
                let requests = await ReviewFixtureTransport.shared.requests(token)
                #expect(requests.map(\.path) == (matches ? ["/api/v1/storage/selection", "/api/v1/storage/scans"] : ["/api/v1/storage/selection"]))
                if matches {
                    let body = try JSONDecoder().decode(ScanRequest.self, from: #require(requests.last).body)
                    #expect(body.root == "/custom" && body.full && body.expectedRootIdentity == "custom-identity")
                } else { #expect(store.error?.contains("couldn’t be verified") == true) }
            }
        }
    }

    @Test func retiredOrCancelledCustomFolderCaptureCannotStartAScan() async throws {
        for retirement in ["stop", "cancel"] {
            try await fixture { store, client, token in
                await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", data: Data(#"{"path":"/custom","identity":"custom-identity"}"#.utf8))
                let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "selection")
                let pending = Task { await store.scan(root: "/custom", bindChosenLocation: true) }
                await gate.waitUntilHeld()
                #expect(store.busyAction == "Checking location…")
                if retirement == "stop" { await store.stop(); #expect(store.client !== client) }
                else { pending.cancel() }
                await gate.release(); await pending.value
                let requests = await ReviewFixtureTransport.shared.requests(token)
                #expect(requests.map(\.path) == ["/api/v1/storage/selection"])
                #expect(store.error == nil && store.busyAction == nil)
            }
        }
    }

    @Test func unavailableFolderCaptureShowsWhereRecoveryIsNeeded() async throws {
        try await fixture { store, _, token in
            let previous = store.status?.last
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", status: 409, data: Data(#"{"error":"fixture unavailable","code":"scan-location-unavailable"}"#.utf8))
            await store.scan(root: "/Volumes/Travel", bindChosenLocation: true)
            #expect(store.liveScan.notice == .locationUnavailable("/Volumes/Travel"))
            #expect(store.status?.last == previous && store.error == nil)
            #expect(store.busyAction == nil && store.liveScan.command == .idle)
            let requests = await ReviewFixtureTransport.shared.requests(token)
            #expect(requests.map(\.path) == ["/api/v1/storage/selection"])
        }
    }

    @Test func repeatedlyUnavailableBoundScanKeepsTheSavedResultAndSelection() async throws {
        try await fixture { store, _, token in
            let previous = try #require(store.status?.last)
            let folder = "/Volumes/Travel"
            let selection: Set<String> = ["/chosen/selected"]
            store.selectedPaths = selection
            let revision = store.resultsRevision
            let failed = Status(version: "0.8.96", scan: ScanState(running: false, root: folder, error: "fixture unavailable", errorCode: "scan-location-changed"), last: previous, defaultRoot: "/chosen", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/scans", status: 202, data: try JSONEncoder().encode(ScanState(running: true)))
            await ReviewFixtureTransport.shared.respondWith(token, path: "/status", data: try JSONEncoder().encode(failed))
            for _ in 0..<2 {
                await store.scan(root: folder, expectedRootIdentity: "travel-identity")
                #expect(store.liveScan.notice == .locationUnavailable(folder))
                #expect(store.status?.last == previous && store.resultsRevision == revision)
                #expect(store.selectedPaths == selection && store.error == nil)
                #expect(store.busyAction == nil && store.liveScan.command == .idle)
            }
            let requests = await ReviewFixtureTransport.shared.requests(token)
            #expect(requests.map(\.path) == ["/api/v1/storage/scans", "/api/v1/status", "/api/v1/storage/scans", "/api/v1/status"])
        }
    }

    @Test func failedCompletionEventKeepsTheSavedWorkspaceLoaded() async throws {
        try await fixture { store, client, token in
            let previous = try #require(store.status?.last)
            let folder = "/Volumes/Travel"
            let failed = Status(version: "0.8.96", scan: ScanState(running: false, root: folder, error: "fixture unavailable", errorCode: "scan-location-changed"), last: previous, defaultRoot: "/chosen", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
            await ReviewFixtureTransport.shared.respondWith(token, path: "/status", data: try JSONEncoder().encode(failed))
            let revision = store.resultsRevision
            try await store.receive(EbbEvent(name: "scan.done", data: Data(#"{"error":"fixture unavailable","stopped":false}"#.utf8)), from: client)
            #expect(store.liveScan.notice == .locationUnavailable(folder))
            #expect(store.status?.last == previous && store.resultsRevision == revision)
            let requests = await ReviewFixtureTransport.shared.requests(token)
            #expect(requests.map(\.path) == ["/api/v1/status"])
        }
    }

    @Test func acknowledgedBoundScanPublishesRunningStatusWithoutLosingSavedIdentity() async throws {
        try await fixture { store, _, token in
            let previous = try #require(store.status?.last)
            let running = Status(version: "0.8.96", scan: ScanState(running: true), last: previous, defaultRoot: "/chosen", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/scans", status: 202, data: try JSONEncoder().encode(ScanState(running: true)))
            await ReviewFixtureTransport.shared.respondWith(token, path: "/status", data: try JSONEncoder().encode(running))
            await store.scan(root: "/chosen")
            #expect(store.status?.scan.running == true && store.status?.last?.rootIdentity == "saved-identity")
            #expect(store.busyAction == nil && store.error == nil)
            let requests = await ReviewFixtureTransport.shared.requests(token)
            #expect(requests.map(\.path) == ["/api/v1/storage/scans", "/api/v1/status"])
        }
    }

    @Test func firstScanRetryKeepsTheSelectedFolderAndNeverFallsBackToTheMac() async throws {
        try await fixture { store, _, token in
            let folder = "/Owned Library/Music"
            let initial = try #require(store.status)
            let stopped = Status(version: initial.version, scan: ScanState(running: false, root: folder, error: "context canceled"), last: nil,
                defaultRoot: initial.defaultRoot, fullDiskAccess: initial.fullDiskAccess, access: initial.access, askAvailable: false, sandboxed: true)
            store.accept(stopped)
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection",
                data: Data(#"{"path":"/Owned Library/Music","identity":"selected-identity"}"#.utf8))
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/scans", status: 202,
                data: try JSONEncoder().encode(ScanState(running: true, root: folder)))
            await ReviewFixtureTransport.shared.respondWith(token, path: "/status", data: try JSONEncoder().encode(stopped))

            await store.scan(root: folder, bindChosenLocation: true)
            #expect(store.liveScan.stopped)
            #expect(store.liveScan.firstScanLocation == .verified(path: folder, identity: "selected-identity"))
            await store.scanCurrentLocation()

            let writes = await ReviewFixtureTransport.shared.requests(token).filter { $0.method == "POST" }
            #expect(writes.map(\.path) == ["/api/v1/storage/selection", "/api/v1/storage/scans", "/api/v1/storage/scans"])
            for request in writes.dropFirst() {
                let body = try JSONDecoder().decode(ScanRequest.self, from: request.body)
                #expect(body.root == folder && body.expectedRootIdentity == "selected-identity" && body.full)
            }

            store.liveScan.notice = .locationUnavailable(folder)
            await store.scanCurrentLocation()
            #expect(store.showStoragePicker)
            #expect(await ReviewFixtureTransport.shared.requests(token).filter { $0.method == "POST" }.count == 3)
        }
    }

    @Test func firstScanWithUnverifiedFolderRequiresAnExplicitSelectionAgain() async throws {
        try await fixture { store, _, token in
            let initial = try #require(store.status)
            store.accept(Status(version: initial.version, scan: ScanState(running: false), last: nil,
                defaultRoot: initial.defaultRoot, fullDiskAccess: initial.fullDiskAccess, access: initial.access, askAvailable: false, sandboxed: true))
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection",
                data: Data(#"{"path":"/Wrong folder","identity":"other-identity"}"#.utf8))
            await store.scan(root: "/Requested folder", bindChosenLocation: true)
            #expect(store.liveScan.firstScanLocation == .unverified("/Requested folder"))
            await store.scanCurrentLocation()
            #expect(store.showStoragePicker)
            #expect(await ReviewFixtureTransport.shared.requests(token).map(\.path) == ["/api/v1/storage/selection"])
        }
    }

}
