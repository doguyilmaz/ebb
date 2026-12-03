import AppKit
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

    private func notify(_ name: Notification.Name, mount: String? = nil, on center: NotificationCenter) async {
        let key = NSWorkspace.volumeURLUserInfoKey
        await Task.detached {
            center.post(name: name, object: nil, userInfo: mount.map { [key: URL(fileURLWithPath: $0)] })
        }.value
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
    }

    @Test(arguments: ["approve", "execute"])
    func permissionRefusalPausesTheSameReviewUntilReadableProofReturns(_ endpoint: String) async throws {
        try await fixture { store, _, token in
            let transport = ReviewFixtureTransport.shared
            let saved = try #require(store.status?.last)
            let identity = try #require(saved.rootIdentity)
            let plan = Plan(id: "owned-bound-review", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                            items: [.init(path: saved.root + "/preview.bin", safety: "caution", action: .init(kind: "trash"))],
                            needsApproval: true, scanLocation: .init(path: saved.root, identity: identity))
            await transport.register(token, reviews: [PendingReview(plan: plan)])
            await transport.respondWith(token, method: "POST", path: "/plans/\(plan.id)/\(endpoint)", status: 409,
                data: Data(#"{"code":"scan-location-access-denied","error":"Owned fixture denied access"}"#.utf8))
            store.engineCapabilities.insert("bound-scan-root-v1")
            store.reviewPlan = plan
            let denied = SavedLocationIssue.diagnosed(saved.root, .accessDenied)
            for _ in 0..<2 {
                do {
                    _ = try await store.execute(plan, approveOnly: false)
                    Issue.record("Performed a review while its saved folder was unreadable")
                } catch PlanReviewError.location(let issue) {
                    #expect(issue == denied)
                }
            }
            #expect(await transport.writes(token) == (endpoint == "approve" ? ["approve"] : ["approve", "execute"]))
            #expect(store.reviewPlan == plan && store.status?.last == saved)
            #expect(store.canRecheckReviewLocation(for: plan, issue: denied))

            for readable in [false, true] {
                var response: [String: Any] = ["path": saved.root, "identity": identity]
                if readable { response["readable"] = true }
                await transport.respondWith(token, method: "POST", path: "/storage/selection",
                    data: try JSONSerialization.data(withJSONObject: response))
                store.recheckSavedLocation()
                await (try #require(store.savedLocationCheck)).value
                #expect(store.currentSavedLocationIssue == (readable ? nil : denied))
                #expect(store.reviewPlan == plan && store.status?.last == saved)
            }
            let checks = await transport.requests(token).filter { $0.path == "/api/v1/storage/selection" }
            #expect(checks.count == 2)
            for check in checks {
                let body = try #require(JSONSerialization.jsonObject(with: check.body) as? [String: Any])
                #expect(body["expectedRootIdentity"] as? String == identity)
                #expect(body["requireReadable"] as? Bool == true)
            }
        }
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
                await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", data: try JSONSerialization.data(withJSONObject: ["path": matches ? "/custom" : "/wrong", "identity": "custom-identity", "readable": true]))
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

    @Test func protectedFolderWithoutReadProofCannotWriteSettingsOrStartAScan() async throws {
        try await fixture { store, _, token in
            let previous = store.status?.last
            store.engineCapabilities = ["bound-scan-root-v1", "settings-compare-v1", "protected-scan-settings-v1"]
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection",
                data: Data(#"{"path":"/custom","identity":"custom-identity"}"#.utf8))
            await store.scan(root: "/custom", bindChosenLocation: true, keepChosenLocation: true)
            #expect(await ReviewFixtureTransport.shared.requests(token).map(\.path) == ["/api/v1/storage/selection"])
            #expect(store.status?.last == previous)
            #expect(store.error?.contains("confirm read access") == true)
        }
    }

    @Test func retiredOrCancelledCustomFolderCaptureCannotStartAScan() async throws {
        for retirement in ["stop", "cancel"] {
            try await fixture { store, client, token in
                await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", data: Data(#"{"path":"/custom","identity":"custom-identity","readable":true}"#.utf8))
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

    @Test func aSpecificCustomFolderRefusalLeavesTheSavedLocationUsable() async throws {
        for (path, failure) in [("/Volumes/Read-only archive", ScanLocationFailure.identityUnavailable),
                                ("/Volumes/Workspace/Online documents", .onlineOnly)] {
            try await fixture { store, _, token in
                let previous = store.status?.last
                await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", status: 409,
                    data: try JSONSerialization.data(withJSONObject: ["code": failure.rawValue, "error": "Fixture refusal"]))
                await store.scan(root: path, bindChosenLocation: true)
                let notice = try #require(store.liveScan.notice)
                #expect(notice.unavailableLocation == path && notice.locationFailure == failure && notice.needsLocationChoice)
                #expect(store.status?.last == previous && !store.savedLocationNeedsChoice && store.error == nil)
                let requests = await ReviewFixtureTransport.shared.requests(token)
                #expect(requests.map(\.path) == ["/api/v1/storage/selection"])
                let request = try #require(requests.first)
                let body = try #require(JSONSerialization.jsonObject(with: request.body) as? [String: Any])
                #expect(body["reportLocationReason"] as? Bool == true)
            }
        }
    }

    @Test func rejectedSavedScanDisablesLiveActionsUntilTheSameIdentityIsVerified() async throws {
        for matches in [true, false] {
            try await fixture { store, _, token in
                let saved = try #require(store.status?.last)
                store.engineCapabilities.insert("bound-scan-root-v1")
                store.selectedPaths = ["/chosen/old-file"]
                await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/scans", status: 409,
                    data: Data(#"{"error":"missing or replaced","code":"scan-location-changed"}"#.utf8))
                await store.scanSavedLocation(full: true)
                #expect(store.currentSavedLocationIssue == .unavailable(saved.root))
                #expect(store.status?.last == saved)
                #expect(store.selectedPaths == ["/chosen/old-file"])

                let response = matches ? #"{"path":"/chosen","identity":"saved-identity","readable":true}"#
                    : #"{"error":"replacement","code":"scan-location-changed"}"#
                await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection",
                    status: matches ? 200 : 409, data: Data(response.utf8))
                store.recheckSavedLocation()
                await store.savedLocationCheck?.value
                #expect(store.currentSavedLocationIssue == (matches ? nil : .changed(saved.root)))
                #expect(store.savedLocationNeedsChoice != matches)
                #expect(store.status?.last == saved && store.selectedPaths == ["/chosen/old-file"])
                let requests = await ReviewFixtureTransport.shared.requests(token)
                #expect(requests.map(\.path) == ["/api/v1/storage/scans", "/api/v1/storage/selection"])
                let selectionRequest = try #require(requests.last)
                let probe = try #require(JSONSerialization.jsonObject(with: selectionRequest.body) as? [String: Any])
                #expect(probe["path"] as? String == saved.root && probe["expectedRootIdentity"] as? String == saved.rootIdentity)
                #expect(probe["reportLocationReason"] as? Bool == true)
            }
        }
    }

    @Test func failedScanStatusAtTheSamePathRechecksTheSavedIdentity() async throws {
        try await fixture { store, _, token in
            let original = try #require(store.status)
            let saved = try #require(original.last)
            store.engineCapabilities.insert("bound-scan-root-v1")
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection",
                data: Data(#"{"path":"/chosen","identity":"saved-identity","readable":true}"#.utf8))
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "selection")
            store.accept(Status(version: original.version, scan: ScanState(running: false, root: saved.root,
                error: "a scan at this path was refused", errorCode: "scan-location-changed"), last: saved,
                defaultRoot: original.defaultRoot, fullDiskAccess: original.fullDiskAccess, access: original.access,
                askAvailable: false, sandboxed: true))
            let verification = try #require(store.savedLocationCheck)
            await gate.waitUntilHeld()
            #expect(store.currentSavedLocationIssue == .unavailable(saved.root))
            #expect(store.liveScan.checkingSavedLocation)
            await gate.release()
            await verification.value
            #expect(store.currentSavedLocationIssue == nil && store.liveScan.notice == nil)
            #expect(!store.savedLocationNeedsChoice && store.status?.last == saved)
            #expect(await ReviewFixtureTransport.shared.requests(token).map(\.path) == ["/api/v1/storage/selection"])
        }
    }

    @Test func repeatedlyUnavailableBoundScanKeepsTheSavedResultAndSelection() async throws {
        try await fixture { store, _, token in
            let previous = try #require(store.status?.last)
            let folder = "/Volumes/Travel"
            let selection: FilePathSet = ["/chosen/selected"]
            store.selectedPaths = selection
            let revision = store.resultsRevision
            let failed = Status(version: "0.8.96", scan: ScanState(running: false, root: folder, error: "fixture unavailable", errorCode: "scan-location-changed"), last: previous, defaultRoot: "/chosen", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/scans", status: 202, data: try JSONEncoder().encode(ScanState(running: true)))
            await ReviewFixtureTransport.shared.respondWith(token, path: "/status", data: try JSONEncoder().encode(failed))
            for _ in 0..<2 {
                await store.scan(root: folder, expectedRootIdentity: "travel-identity")
                #expect(store.liveScan.notice == .locationUnavailable(folder))
                #expect(store.currentSavedLocationIssue == nil && !store.savedLocationNeedsChoice)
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

    @Test(arguments: [ScanLocationFailure.onlineOnly, .identityUnavailable, .accessDenied])
    func failedBoundCompletionKeepsItsDiagnosisUntilIdentityReturns(_ failure: ScanLocationFailure) async throws {
        try await fixture { store, client, token in
            let transport = ReviewFixtureTransport.shared
            let previous = try #require(store.status)
            let saved = try #require(previous.last)
            let selected = saved.root + "/checked.txt"
            store.selectedPaths = [selected]
            store.engineCapabilities.insert("bound-scan-root-v1")
            let terminal = Status(version: previous.version, scan: ScanState(running: false, root: saved.root,
                error: "Fixture refusal", errorCode: failure.rawValue), last: saved, defaultRoot: previous.defaultRoot,
                fullDiskAccess: previous.fullDiskAccess, access: previous.access, askAvailable: false, sandboxed: true)
            await transport.respondWith(token, path: "/status", data: try JSONEncoder().encode(terminal))
            await transport.respondWith(token, method: "POST", path: "/storage/selection", status: 409,
                data: try JSONSerialization.data(withJSONObject: ["error": "Still unavailable", "code": failure.rawValue]))
            try await store.receive(EbbEvent(name: "scan.done", data: Data(#"{"error":"Fixture refusal"}"#.utf8)), from: client)
            await (try #require(store.savedLocationCheck)).value

            let unavailable = SavedLocationIssue.diagnosed(saved.root, failure)
            #expect(store.currentSavedLocationIssue == unavailable)
            #expect(store.liveScan.displayedNotice == .locationUnavailable(saved.root, failure: failure))
            #expect(!store.canReviewCleanupFindings && store.error == nil)
            #expect(store.status?.last == saved && store.selectedPaths == [selected])

            await transport.respondWith(token, method: "POST", path: "/storage/selection",
                data: Data(#"{"path":"/chosen","identity":"saved-identity"}"#.utf8))
            store.recheckSavedLocation()
            await (try #require(store.savedLocationCheck)).value
            #expect(store.currentSavedLocationIssue == unavailable)
            #expect(!store.canReviewCleanupFindings)
            await transport.respondWith(token, method: "POST", path: "/storage/selection",
                data: Data(#"{"path":"/chosen","identity":"saved-identity","readable":true}"#.utf8))
            store.recheckSavedLocation()
            await (try #require(store.savedLocationCheck)).value
            #expect(store.currentSavedLocationIssue == nil && store.liveScan.notice == nil)
            #expect(store.status?.last == saved && store.selectedPaths == [selected])
            let requests = await transport.requests(token)
            #expect(requests.map(\.path) == ["/api/v1/status"] + Array(repeating: "/api/v1/storage/selection", count: 3))
            for request in requests.dropFirst() {
                let body = try #require(JSONSerialization.jsonObject(with: request.body) as? [String: Any])
                #expect(body["expectedRootIdentity"] as? String == saved.rootIdentity)
                #expect(body["requireReadable"] as? Bool == true)
            }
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
                data: Data(#"{"path":"/Owned Library/Music","identity":"selected-identity","readable":true}"#.utf8))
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
                data: Data(#"{"path":"/Wrong folder","identity":"other-identity","readable":true}"#.utf8))
            await store.scan(root: "/Requested folder", bindChosenLocation: true)
            #expect(store.liveScan.firstScanLocation == .unverified("/Requested folder"))
            await store.scanCurrentLocation()
            #expect(store.showStoragePicker)
            #expect(await ReviewFixtureTransport.shared.requests(token).map(\.path) == ["/api/v1/storage/selection"])
        }
    }

    @Test func unmountingTheSavedVolumeRedirectsScansUntilAnExplicitNewScan() async throws {
        try await fixture { store, client, token in
            let initial = try #require(store.status)
            let root = "/Volumes/Field Disk/Projects"
            let saved = Meta(id: "field", time: "", root: root, rootIdentity: "field-identity")
            func status(_ snapshot: Meta) -> Status {
                Status(version: initial.version, scan: ScanState(running: false), last: snapshot,
                       defaultRoot: initial.defaultRoot, fullDiskAccess: initial.fullDiskAccess,
                       access: initial.access, askAvailable: false, sandboxed: true)
            }
            store.accept(status(saved))
            let notifications = NotificationCenter()
            store.observeStorageVolumes(notifications)
            await notify(NSWorkspace.didUnmountNotification, mount: "/Volumes/Field", on: notifications)
            #expect(!store.savedLocationNeedsChoice)
            await notify(NSWorkspace.willUnmountNotification, mount: "/Volumes/Field Disk", on: notifications)
            #expect(!store.savedLocationNeedsChoice)

            await notify(NSWorkspace.didUnmountNotification, mount: "/Volumes/Field Disk", on: notifications)
            #expect(store.savedLocationNeedsChoice)
            #expect(store.liveScan.displayedNotice == .locationUnavailable(root))
            #expect(store.status?.last == saved)
            await notify(NSWorkspace.didMountNotification, mount: "/Volumes/Field Disk", on: notifications)
            store.accept(status(saved))
            await store.scanCurrentLocation()
            #expect(store.showStoragePicker)
            store.showStoragePicker = false
            await SavedScanSource(store: store).checkChanges(in: store)
            #expect(store.showStoragePicker)
            #expect(await ReviewFixtureTransport.shared.requests(token).isEmpty)

            let replacement = Meta(id: "fresh", time: "", root: root, rootIdentity: "replacement-identity")
            store.engineCapabilities.insert("bound-scan-root-v1")
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection",
                data: Data(#"{"path":"/Volumes/Field Disk/Projects","identity":"replacement-identity","readable":true}"#.utf8))
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/scans", status: 202,
                data: try JSONEncoder().encode(ScanState(running: true, root: root)))
            await ReviewFixtureTransport.shared.respondWith(token, path: "/status", data: try JSONEncoder().encode(status(replacement)))
            await store.scan(root: root, expectedRootIdentity: "replacement-identity")
            await store.savedLocationCheck?.value
            #expect(store.client === client)
            #expect(store.status?.last == replacement)
            #expect(!store.savedLocationNeedsChoice && store.liveScan.displayedNotice == nil)
            let requests = await ReviewFixtureTransport.shared.requests(token).filter { $0.method == "POST" }
            #expect(requests.map(\.path) == ["/api/v1/storage/scans", "/api/v1/storage/selection"])
            #expect(try JSONDecoder().decode(ScanRequest.self, from: #require(requests.first).body).expectedRootIdentity == "replacement-identity")
        }
    }

    @Test func delayedScanCompletionRetainsEjectForFirstAndExistingResults() async throws {
        let mount = "/Volumes/Review Disk"
        let root = mount + "/Projects"
        for previousRoot in [nil, "/chosen", root] as [String?] {
            try await fixture { store, _, token in
                let initial = try #require(store.status)
                let past = previousRoot.map { Meta(id: "before", time: "", root: $0, rootIdentity: "old-identity") }
                let saved = Meta(id: "after", time: "", root: root, rootIdentity: "scan-identity")
                func status(_ snapshot: Meta?) -> Status {
                    Status(version: initial.version, scan: ScanState(running: false, root: snapshot?.root), last: snapshot,
                           defaultRoot: initial.defaultRoot, fullDiskAccess: initial.fullDiskAccess, access: initial.access,
                           askAvailable: false, sandboxed: true)
                }
                store.accept(status(past))
                store.engineCapabilities.insert("bound-scan-root-v1")
                let notifications = NotificationCenter()
                store.observeStorageVolumes(notifications)
                await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/scans", status: 202,
                    data: try JSONEncoder().encode(ScanState(running: true, root: root)))
                await ReviewFixtureTransport.shared.respondWith(token, path: "/status", data: try JSONEncoder().encode(status(saved)))
                await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", status: 409,
                    data: Data(#"{"code":"scan-location-unavailable","error":"Fixture disk was ejected"}"#.utf8))
                let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "status")
                let scan = Task { await store.scan(root: root, expectedRootIdentity: "scan-identity") }
                await gate.waitUntilHeld()
                await notify(NSWorkspace.didUnmountNotification, mount: mount, on: notifications)
                #expect(store.savedLocationNeedsChoice == (previousRoot == root))
                await gate.release()
                await scan.value
                await store.savedLocationCheck?.value
                #expect(store.status?.last == saved)
                #expect(store.liveScan.savedLocationIssue == .unmounted(root))
                #expect(store.error == nil)
                await store.scanCurrentLocation()
                #expect(store.showStoragePicker)
                let posts = await ReviewFixtureTransport.shared.requests(token).filter { $0.method == "POST" }
                #expect(posts.map(\.path) == ["/api/v1/storage/scans", "/api/v1/storage/selection"])
            }
        }
    }

    @Test func anEjectRetiresTheVerificationFromAnEarlierCompletion() async throws {
        try await fixture { store, _, token in
            let initial = try #require(store.status)
            let mount = "/Volumes/Field Disk"
            let root = mount + "/Projects"
            func status(_ id: String) -> Status {
                Status(version: initial.version, scan: ScanState(running: false, root: root),
                       last: Meta(id: id, time: "", root: root, rootIdentity: "field-identity"), defaultRoot: initial.defaultRoot,
                       fullDiskAccess: initial.fullDiskAccess, access: initial.access, askAvailable: false, sandboxed: true)
            }
            store.accept(status("original"))
            store.engineCapabilities.insert("bound-scan-root-v1")
            let notifications = NotificationCenter()
            store.observeStorageVolumes(notifications)
            await notify(NSWorkspace.didUnmountNotification, mount: mount, on: notifications)
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection",
                data: Data(#"{"path":"/Volumes/Field Disk/Projects","identity":"field-identity","readable":true}"#.utf8))
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "selection")
            store.accept(status("delayed"))
            #expect(store.savedLocationNeedsChoice)
            let check = try #require(store.savedLocationCheck)
            await gate.waitUntilHeld()
            await notify(NSWorkspace.didUnmountNotification, mount: mount, on: notifications)
            await gate.release()
            await check.value
            #expect(check.isCancelled)
            #expect(store.liveScan.savedLocationIssue == .unmounted(root))

            store.accept(status("verified"))
            await store.savedLocationCheck?.value
            #expect(!store.savedLocationNeedsChoice)
            #expect(store.liveScan.savedLocationIssue == nil)
        }
    }

    @Test func anUnavailableDifferentFolderDoesNotBlockTheSavedLocation() async throws {
        try await fixture { store, _, token in
            store.liveScan.notice = .locationUnavailable("/different")
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/scans", status: 409,
                data: Data(#"{"error":"fixture busy","code":"operation-busy"}"#.utf8))
            await store.scanCurrentLocation()
            #expect(!store.showStoragePicker)
            #expect(await ReviewFixtureTransport.shared.requests(token).map(\.path) == ["/api/v1/storage/scans"])
        }
    }

    @Test func aRemountVerifiesOnlyTheSavedSourceAndNeverStartsAScan() async throws {
        for reply in ["same", "different", "absent"] {
            try await fixture { store, _, token in
                let transport = ReviewFixtureTransport.shared
                let initial = try #require(store.status)
                let mount = "/Volumes/Archive"
                let root = mount + "/Projects"
                let saved = Meta(id: "archive", time: "", root: root, rootIdentity: "archive-identity")
                store.engineCapabilities.insert("bound-scan-root-v1")
                store.accept(Status(version: initial.version, scan: ScanState(running: false), last: saved,
                    defaultRoot: initial.defaultRoot, fullDiskAccess: initial.fullDiskAccess,
                    access: initial.access, askAvailable: false, sandboxed: true))
                let directoryRevision = store.exploreState.directoryRevision
                let checked = root + "/checked.txt"
                store.selectedPaths.insert(checked)
                let notifications = NotificationCenter()
                store.observeStorageVolumes(notifications)
                await notify(NSWorkspace.didUnmountNotification, mount: mount, on: notifications)
                await notify(NSWorkspace.didMountNotification, mount: "/Volumes/Arch", on: notifications)
                #expect(await transport.requests(token).isEmpty)

                let (status, body, expectedIssue): (Int, String, SavedLocationIssue?) = switch reply {
                case "same": (200, #"{"path":"/Volumes/Archive/Projects","identity":"archive-identity","readable":true}"#, nil)
                case "different": (409, #"{"code":"scan-location-changed","error":"Another volume is mounted"}"#, .changed(root))
                default: (409, #"{"code":"scan-location-unavailable","error":"Still unavailable"}"#, .unmounted(root))
                }
                await transport.respondWith(token, method: "POST", path: "/storage/selection", status: status, data: Data(body.utf8))
                await notify(NSWorkspace.didMountNotification, mount: mount, on: notifications)
                await store.savedLocationCheck?.value
                #expect(!store.liveScan.checkingSavedLocation && !store.showStoragePicker && store.status?.last == saved)
                #expect(store.selectedPaths == [checked])
                #expect(store.currentSavedLocationIssue == expectedIssue)
                #expect(store.exploreState.directoryRevision == directoryRevision + (reply == "same" ? 1 : 0))
                let requests = await transport.requests(token)
                #expect(requests.map(\.path) == ["/api/v1/storage/selection"])
                let request = try #require(requests.first)
                let selection = try #require(JSONSerialization.jsonObject(with: request.body) as? [String: Any])
                #expect(selection["path"] as? String == root && selection["expectedRootIdentity"] as? String == "archive-identity")
                #expect(selection["reportLocationReason"] as? Bool == true)
                if reply == "different" {
                    store.recheckSavedLocation()
                    #expect(store.savedLocationCheck == nil)
                    #expect(await transport.requests(token).count == 1)

                    await notify(NSWorkspace.didMountNotification, mount: mount, on: notifications)
                    await store.savedLocationCheck?.value
                    #expect(await transport.requests(token).map(\.path) == ["/api/v1/storage/selection", "/api/v1/storage/selection"])
                    #expect(store.currentSavedLocationIssue == .changed(root))
                    #expect(store.status?.last == saved && store.selectedPaths == [checked])
                }
            }
        }
    }

    @Test func manualConnectionCheckCanRecoverAnUnavailableFolderAndMountSupersedesIt() async throws {
        try await fixture { store, _, token in
            let transport = ReviewFixtureTransport.shared
            store.engineCapabilities.insert("bound-scan-root-v1")
            store.liveScan.savedLocationIssue = .unavailable("/chosen")
            store.liveScan.notice = .locationUnavailable("/chosen")
            await transport.respondWith(token, method: "POST", path: "/storage/selection",
                data: Data(#"{"path":"/chosen","identity":"saved-identity","readable":true}"#.utf8))
            let gate = await transport.hold(token, endpoint: "selection")
            store.recheckSavedLocation()
            let first = try #require(store.savedLocationCheck)
            await gate.waitUntilHeld()
            #expect(store.liveScan.checkingSavedLocation && store.savedLocationNeedsChoice)
            store.recheckSavedLocation()
            #expect(await transport.requests(token).count == 1)
            let notifications = NotificationCenter()
            store.observeStorageVolumes(notifications)
            await notify(NSWorkspace.didMountNotification, mount: "/chosen", on: notifications)
            #expect(first.isCancelled)
            await gate.release()
            await first.value
            await store.savedLocationCheck?.value
            #expect(store.liveScan.displayedNotice == nil && !store.liveScan.checkingSavedLocation)
            #expect(await transport.requests(token).map(\.path) == ["/api/v1/storage/selection", "/api/v1/storage/selection"])

            // A provider folder may become readable again without a mount event.
            store.liveScan.savedLocationIssue = .unavailable("/chosen")
            store.recheckSavedLocation()
            await (try #require(store.savedLocationCheck)).value
            #expect(store.currentSavedLocationIssue == nil && !store.liveScan.checkingSavedLocation)
            let requests = await transport.requests(token)
            #expect(requests.count == 3 && requests.allSatisfy { $0.path == "/api/v1/storage/selection" })
        }
    }

    @Test func mountRechecksTheSavedSourceEvenWhenNoEjectWasObserved() async throws {
        try await fixture { store, _, token in
            let transport = ReviewFixtureTransport.shared
            let saved = try #require(store.status?.last)
            let checked = saved.root + "/checked.txt"
            store.selectedPaths = [checked]
            store.engineCapabilities.insert("bound-scan-root-v1")
            let center = NotificationCenter()
            store.observeStorageVolumes(center)
            await transport.respondWith(token, method: "POST", path: "/storage/selection", status: 409,
                data: Data(#"{"code":"scan-location-changed","error":"Replacement fixture"}"#.utf8))
            await notify(NSWorkspace.didMountNotification, mount: saved.root + "-other", on: center)
            #expect(store.savedLocationCheck == nil)
            let replacementGate = await transport.hold(token, endpoint: "selection")
            await notify(NSWorkspace.didMountNotification, mount: saved.root, on: center)
            let replacement = store.savedLocationCheck
            await replacementGate.release()
            await (try #require(replacement)).value
            #expect(store.currentSavedLocationIssue == .changed(saved.root))
            #expect(!store.canReviewCleanupFindings)
            #expect(store.status?.last == saved && store.selectedPaths == [checked])

            let revision = store.exploreState.directoryRevision
            let original = try JSONSerialization.data(withJSONObject: ["path": saved.root, "identity": "saved-identity", "readable": true])
            await transport.respondWith(token, method: "POST", path: "/storage/selection", data: original)
            let returnGate = await transport.hold(token, endpoint: "selection")
            await notify(NSWorkspace.didMountNotification, mount: saved.root, on: center)
            let restored = store.savedLocationCheck
            await returnGate.release()
            await (try #require(restored)).value
            #expect(store.currentSavedLocationIssue == nil)
            #expect(store.exploreState.directoryRevision == revision + 1)
            #expect(store.status?.last == saved && store.selectedPaths == [checked])
            #expect(await transport.writes(token) == ["selection", "selection"])
        }
    }

    @Test func wakeSupersedesAPreSleepCheckAndKeepsTheOfflineProviderDraft() async throws {
        try await fixture { store, _, token in
            let transport = ReviewFixtureTransport.shared
            let saved = try #require(store.status?.last)
            let checked = saved.root + "/checked.txt"
            store.selectedPaths = [checked]
            store.engineCapabilities.insert("bound-scan-root-v1")
            let center = NotificationCenter()
            store.observeStorageVolumes(center)
            await transport.respondWith(token, method: "POST", path: "/storage/selection", status: 409,
                data: Data(#"{"code":"scan-location-online-only","error":"Provider folder is online only"}"#.utf8))
            let gate = await transport.hold(token, endpoint: "selection")
            store.revalidateSavedLocationOnActivation()
            let beforeSleep = try #require(store.savedLocationCheck)
            await gate.waitUntilHeld()
            await notify(NSWorkspace.didWakeNotification, on: center)
            let afterWake = store.savedLocationCheck
            let retired = beforeSleep.isCancelled
            await gate.release()
            await beforeSleep.value
            await afterWake?.value
            #expect(retired)
            #expect(store.currentSavedLocationIssue == .diagnosed(saved.root, .onlineOnly))
            #expect(store.status?.last == saved && store.selectedPaths == [checked])
            #expect(await transport.requests(token).map(\.path) == ["/api/v1/storage/selection", "/api/v1/storage/selection"])
        }
    }

    @Test func reconnectDoesNotScanUntilAnExplicitFullRescan() async throws {
        try await fixture { store, _, token in
            let transport = ReviewFixtureTransport.shared
            let saved = try #require(store.status?.last)
            store.engineCapabilities.formUnion(["bound-scan-root-v1", "bound-scan-update-v1"])
            store.selectedPaths = ["/chosen/keep.txt"]
            await transport.respondWith(token, method: "POST", path: "/storage/selection", status: 409,
                data: Data(#"{"code":"scan-location-remounted","error":"fixture remount"}"#.utf8))
            store.revalidateSavedLocationOnActivation()
            await (try #require(store.savedLocationCheck)).value
            #expect(store.currentSavedLocationIssue == .diagnosed(saved.root, .remounted))
            #expect(!store.canUseSavedLocation && store.status?.last == saved)
            #expect(await transport.writes(token) == ["selection"])

            await transport.respondWith(token, method: "POST", path: "/storage/selection",
                data: Data(#"{"path":"/chosen","identity":"reconnected-identity","readable":true}"#.utf8))
            await transport.respondWith(token, method: "POST", path: "/storage/scans", status: 409,
                data: Data(#"{"code":"operation-busy","error":"fixture busy"}"#.utf8))
            await store.rescanRemountedLocation()
            let requests = await transport.requests(token)
            #expect(requests.map(\.path) == ["/api/v1/storage/selection", "/api/v1/storage/selection", "/api/v1/storage/scans"])
            let capture = try #require(JSONSerialization.jsonObject(with: requests[1].body) as? [String: Any])
            #expect(capture["expectedRootIdentity"] as? String == saved.rootIdentity)
            #expect(capture["acceptRemountedRoot"] as? Bool == true)
            let scan = try JSONDecoder().decode(ScanRequest.self, from: requests[2].body)
            #expect(scan.root == saved.root && scan.full && scan.expectedRootIdentity == "reconnected-identity")
            #expect(!store.canUseSavedLocation && store.status?.last == saved && store.selectedPaths == ["/chosen/keep.txt"])
        }
    }

    @Test func remountCaptureCannotScanAfterAnotherSnapshotArrives() async throws {
        try await fixture { store, _, token in
            let transport = ReviewFixtureTransport.shared
            let previous = try #require(store.status)
            store.liveScan.savedLocationIssue = .diagnosed("/chosen", .remounted)
            await transport.respondWith(token, method: "POST", path: "/storage/selection",
                data: Data(#"{"path":"/chosen","identity":"remounted-identity","readable":true}"#.utf8))
            let gate = await transport.hold(token, endpoint: "selection")
            let pending = Task { await store.rescanRemountedLocation() }
            await gate.waitUntilHeld()
            store.status = Status(version: previous.version, scan: previous.scan,
                last: Meta(id: "newer", time: "", root: "/chosen", rootIdentity: "newer-identity"),
                defaultRoot: previous.defaultRoot, fullDiskAccess: previous.fullDiskAccess,
                access: previous.access, askAvailable: previous.askAvailable, sandboxed: previous.sandboxed)
            await gate.release()
            await pending.value
            #expect(await transport.writes(token) == ["selection"])
            #expect(store.status?.last?.id == "newer" && store.busyAction == nil)
        }
    }

    @Test func exactCopiesWaitForTheRecordedDiskButIndependentFoldersStayAvailable() async throws {
        try await fixture { store, _, token in
            let transport = ReviewFixtureTransport.shared
            let saved = try #require(store.status?.last)
            let result = DuplicateResult(root: saved.root, time: "saved", groups: [
                DuplicateGroup(size: 2 << 20, copies: [.init(path: "/chosen/one.mov"), .init(path: "/chosen/two.mov")])
            ], minSize: 1 << 20, verification: "stable-files-v1")
            store.section = .duplicates
            store.duplicates = .init(result: result)
            store.engineCapabilities.formUnion(["bound-scan-root-v1", "independent-folder-duplicates-v1"])
            let captured = try #require(store.duplicateSearchActions(minimum: 1).primary)
            await transport.respondWith(token, method: "POST", path: "/duplicates", status: 202,
                data: try JSONEncoder().encode(DuplicatesState(result: result)))
            await transport.respondWith(token, method: "POST", path: "/storage/selection",
                data: Data(#"{"path":"/chosen","identity":"saved-identity","readable":true}"#.utf8))
            let gate = await transport.hold(token, endpoint: "selection")
            store.revalidateSavedLocationOnActivation()
            let check = try #require(store.savedLocationCheck)
            await gate.waitUntilHeld()

            #expect(store.currentSavedLocationIssue == nil)
            #expect(store.duplicateSavedLocationIssue == .checking(saved.root))
            #expect(store.duplicateSearchActions(minimum: 1).current == nil)
            #expect(store.duplicateSearchActions(minimum: 1).repeatLast == nil)
            await store.runDuplicateSearch(captured)
            await store.findDuplicates(minSize: 1 << 20)
            #expect(await transport.requests(token).allSatisfy { $0.path == "/api/v1/storage/selection" })
            #expect(store.displayedDuplicates?.result == result && store.error == nil)

            store.duplicateChoices.independentFolder = "/separate-folder"
            #expect(store.duplicateSavedLocationIssue == nil)
            #expect(store.duplicateSearchActions(minimum: 1).primary != nil)
            store.duplicateChoices.independentFolder = nil

            await gate.release()
            await check.value
            #expect(store.duplicateSavedLocationIssue == nil)
            #expect(store.displayedDuplicates?.result == result)
            let restored = try #require(store.duplicateSearchActions(minimum: 1).primary)
            await store.runDuplicateSearch(restored)
            #expect(await transport.writes(token).filter { $0 == "duplicates" }.count == 1)
        }
    }

    @Test func activationRechecksAProviderFolderWithoutMountEventsAndPreservesTheDraft() async throws {
        try await fixture { store, _, token in
            let transport = ReviewFixtureTransport.shared
            store.engineCapabilities.formUnion(["bound-scan-root-v1", "browse-review-scan-v1"])
            let saved = try #require(store.status?.last)
            let checked = saved.root + "/checked.txt"
            store.selectedPaths.insert(checked)
            let originalDirectoryRevision = store.exploreState.directoryRevision
            await transport.respondWith(token, method: "POST", path: "/storage/selection", status: 409,
                data: Data(#"{"code":"scan-location-unavailable","error":"Folder is offline"}"#.utf8))

            let gate = await transport.hold(token, endpoint: "selection")
            store.revalidateSavedLocationOnActivation()
            let offline = try #require(store.savedLocationCheck)
            await gate.waitUntilHeld()
            #expect(store.liveScan.checkingSavedLocation && !store.canUseSavedLocation)
            #expect(store.currentSavedLocationIssue == nil)
            #expect(!store.canReviewCleanupFindings)
            #expect(CleanupReviewAvailability(store: store) == .checkingLocation)
            await store.scanSavedLocation(full: true)
            await store.plan(.init(paths: [checked], pathScanId: saved.id, source: "ui"))
            store.togglePath(saved.root + "/newly-checked.txt")
            #expect(store.selectedPaths == [checked] && !store.showStoragePicker)
            store.revalidateSavedLocationOnActivation()
            #expect(await transport.requests(token).count == 1)
            #expect(!offline.isCancelled)
            await gate.release()
            await offline.value
            #expect(store.savedLocationCheck == nil)
            #expect(store.currentSavedLocationIssue == .unavailable(saved.root))
            #expect(!store.canReviewCleanupFindings)

            await transport.respondWith(token, method: "POST", path: "/storage/selection",
                data: Data(#"{"path":"/chosen","identity":"saved-identity","readable":true}"#.utf8))
            store.revalidateSavedLocationOnActivation()
            await (try #require(store.savedLocationCheck)).value
            #expect(store.currentSavedLocationIssue == nil)
            #expect(store.exploreState.directoryRevision == originalDirectoryRevision + 1)
            #expect(store.status?.last == saved && store.selectedPaths == [checked])
            #expect(!store.showStoragePicker && store.error == nil && !store.liveScan.checkingSavedLocation)
            let requests = await transport.requests(token)
            #expect(requests.map(\.path) == ["/api/v1/storage/selection", "/api/v1/storage/selection"])
            for request in requests {
                let selection = try #require(JSONSerialization.jsonObject(with: request.body) as? [String: Any])
                #expect(selection["path"] as? String == saved.root && selection["expectedRootIdentity"] as? String == "saved-identity")
                #expect(selection["reportLocationReason"] as? Bool == true)
            }
        }
    }

    @Test func activationDoesNotAcceptAReplacementOrMarkATransientFailureAsDisconnected() async throws {
        try await fixture { store, _, token in
            let transport = ReviewFixtureTransport.shared
            store.engineCapabilities.insert("bound-scan-root-v1")
            await transport.respondWith(token, method: "POST", path: "/storage/selection", status: 503,
                data: Data(#"{"error":"Service temporarily unavailable"}"#.utf8))
            store.revalidateSavedLocationOnActivation()
            await (try #require(store.savedLocationCheck)).value
            #expect(store.currentSavedLocationIssue == .unverified("/chosen"))
            #expect(!store.canUseSavedLocation)
            #expect(store.error == nil)

            await transport.respondWith(token, method: "POST", path: "/storage/selection", status: 409,
                data: Data(#"{"code":"scan-location-changed","error":"Another folder occupies this path"}"#.utf8))
            store.revalidateSavedLocationOnActivation()
            await (try #require(store.savedLocationCheck)).value
            #expect(store.currentSavedLocationIssue == .changed("/chosen"))
            store.revalidateSavedLocationOnActivation()
            #expect(store.savedLocationCheck == nil)
            #expect(await transport.requests(token).count == 2)
            await store.scanSavedLocation(full: false)
            #expect(store.showStoragePicker)
            #expect(await transport.requests(token).count == 2)
        }
    }

    @Test func specificSavedLocationRefusalsRecoverOnlyAfterVerifyingTheOriginalIdentity() async throws {
        for failure in [ScanLocationFailure.onlineOnly, .identityUnavailable] {
            for returnsOriginal in [true, false] {
                try await fixture { store, _, token in
                    let transport = ReviewFixtureTransport.shared
                    store.engineCapabilities.insert("bound-scan-root-v1")
                    let saved = try #require(store.status?.last)
                    let checked = saved.root + "/checked.txt"
                    store.selectedPaths.insert(checked)
                    let directoryRevision = store.exploreState.directoryRevision
                    store.liveScan.savedLocationIssue = .unavailable(saved.root)
                    await transport.respondWith(token, method: "POST", path: "/storage/selection", status: 409,
                        data: try JSONSerialization.data(withJSONObject: ["code": failure.rawValue, "error": "Owned fixture refusal"]))
                    store.revalidateSavedLocationOnActivation()
                    await (try #require(store.savedLocationCheck)).value

                    #expect(store.currentSavedLocationIssue == .diagnosed(saved.root, failure))
                    #expect(store.liveScan.displayedNotice?.locationFailure == failure)
                    #expect(!store.canReviewCleanupFindings)
                    store.togglePath(saved.root + "/another.txt")
                    #expect(store.selectedPaths == [checked])

                    let response = try JSONSerialization.data(withJSONObject: ["path": saved.root,
                        "identity": returnsOriginal ? try #require(saved.rootIdentity) : "other-identity", "readable": true])
                    await transport.respondWith(token, method: "POST", path: "/storage/selection", data: response)
                    store.recheckSavedLocation()
                    await (try #require(store.savedLocationCheck)).value
                    #expect(store.currentSavedLocationIssue == (returnsOriginal ? nil : .changed(saved.root)))
                    #expect(store.exploreState.directoryRevision == directoryRevision + (returnsOriginal ? 1 : 0))
                    #expect(store.selectedPaths == [checked] && store.status?.last == saved)
                    #expect(!store.showStoragePicker)
                    let requests = await transport.requests(token)
                    #expect(requests.map(\.path) == ["/api/v1/storage/selection", "/api/v1/storage/selection"])
                }
            }
        }
    }

}
