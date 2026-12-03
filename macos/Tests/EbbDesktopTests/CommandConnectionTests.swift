import EbbCore
import Foundation
import Testing
@testable import EbbDesktop

@MainActor
struct CommandConnectionTests {
    private func fixture(_ body: (EbbStore, EbbClient, String, String) async throws -> Void) async throws {
        let oldToken = "command-old-" + UUID().uuidString, newToken = "command-new-" + UUID().uuidString
        await ReviewFixtureTransport.shared.register(oldToken, reviews: [])
        await ReviewFixtureTransport.shared.register(newToken, reviews: [])
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let url = try #require(URL(string: "http://127.0.0.1:47439/api/v1"))
        let old = try EbbClient(baseURL: url, token: oldToken, session: session)
        let newer = try EbbClient(baseURL: url, token: newToken, session: session)
        let store = EbbStore(connectionProvider: { newer }); store.connection = .ready(old)
        store.status = status("old"); store.section = .maintenance
        do { try await body(store, newer, oldToken, newToken) }
        catch { await store.stop(); await ReviewFixtureTransport.shared.unregister(oldToken); await ReviewFixtureTransport.shared.unregister(newToken); throw error }
        await store.stop(); await ReviewFixtureTransport.shared.unregister(oldToken); await ReviewFixtureTransport.shared.unregister(newToken)
    }
    private func status(_ name: String) -> Status {
        Status(version: "0.8.23", scan: ScanState(running: false), last: Meta(id: name, time: "2026-11-14T12:00:00Z", root: "/" + name), defaultRoot: "/" + name, fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
    }
    private func settings(_ root: String) -> Settings {
        Settings(root: root, threads: 0, staleDays: 90, largeFile: "1GB", backgroundScans: false, lowSpaceGb: 20)
    }
    private func respond<T: Encodable>(_ token: String, method: String = "GET", path: String, value: T) async throws {
        await ReviewFixtureTransport.shared.respondWith(token, method: method, path: path, data: try JSONEncoder().encode(value))
    }

    private let chosenFolder = "/owned/Studio [A]"
    private let chosenFolderRule = "/owned/Studio \\[A\\]/**"
    private let chosenIdentity = "mac1:chosen-folder"

    private func prepareProtectedScan(_ store: EbbStore, token: String, protect: [String]) async throws -> Settings {
        store.engineCapabilities = ["bound-scan-root-v1", "settings-compare-v1", "literal-protection-folders-v1", "protected-scan-settings-v1"]
        let original = Settings(root: "/default", threads: 6, staleDays: 45, largeFile: "5GiB", protect: protect,
                                backgroundScans: true, lowSpaceGb: 35)
        try await respond(token, path: "/settings", value: original)
        await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection",
            data: try JSONSerialization.data(withJSONObject: ["path": chosenFolder, "identity": chosenIdentity, "readable": true]))
        try await respond(token, method: "POST", path: "/storage/scans", value: ScanState(running: true))
        try await respond(token, path: "/status", value: status("old"))
        return original
    }

    @Test func protectedScanConfirmsTheLiteralRuleBeforeStartingTheBoundScan() async throws {
        try await fixture { store, _, token, _ in
            let original = try await prepareProtectedScan(store, token: token, protect: ["~/Documents/**"])
            let saved = Settings(root: original.root, threads: original.threads, staleDays: original.staleDays,
                                 largeFile: original.largeFile, protect: original.protect + [chosenFolderRule],
                                 backgroundScans: original.backgroundScans, lowSpaceGb: original.lowSpaceGb)
            store.settings = original
            store.preferencesState.accept(original)
            store.preferencesState.root = "/unsaved/draft"
            try await respond(token, method: "POST", path: "/settings/compare", value: saved)

            await store.scan(root: chosenFolder, bindChosenLocation: true, keepChosenLocation: true)

            let requests = await ReviewFixtureTransport.shared.requests(token)
            #expect(requests.prefix(5).map(\.path) == ["/api/v1/storage/selection", "/api/v1/settings",
                "/api/v1/settings/compare", "/api/v1/storage/scans", "/api/v1/status"])
            let comparisonRequest = try #require(requests.first { $0.path == "/api/v1/settings/compare" })
            let comparison = try JSONDecoder().decode([String: Settings].self, from: comparisonRequest.body)
            #expect(comparison == ["expected": original, "desired": saved])
            let scanRequest = try #require(requests.first { $0.path == "/api/v1/storage/scans" })
            let scan = try JSONDecoder().decode(ScanRequest.self, from: scanRequest.body)
            #expect(scan.root == chosenFolder && scan.expectedRootIdentity == chosenIdentity && scan.full)
            #expect(store.settings == saved)
            #expect(store.preferencesState.root == "/unsaved/draft" && store.preferencesState.newerSettings == saved)
        }
    }

    @Test func chosenFolderDoesNotRewriteSettingsWithoutARequestedNewRule() async throws {
        for alreadyProtected in [false, true] {
            try await fixture { store, _, token, _ in
                _ = try await prepareProtectedScan(store, token: token, protect: alreadyProtected ? [chosenFolderRule] : [])

                await store.scan(root: chosenFolder, bindChosenLocation: true, keepChosenLocation: alreadyProtected)

                let requests = await ReviewFixtureTransport.shared.requests(token)
                #expect(requests.filter { $0.path == "/api/v1/settings" }.map(\.method) == (alreadyProtected ? ["GET"] : []))
                #expect(!requests.contains { $0.path == "/api/v1/settings/compare" })
                #expect(requests.contains { $0.path == "/api/v1/storage/scans" })
            }
        }
    }

    @Test func protectedScanStopsOnConflictOrMissingConfirmation() async throws {
        for conflict in [false, true] {
            try await fixture { store, _, token, _ in
                let original = try await prepareProtectedScan(store, token: token, protect: ["~/Documents/**"])
                store.status = nil
                store.liveScan.firstScanLocation = .verified(path: "/earlier", identity: "mac1:earlier")
                if conflict {
                    await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/settings/compare", status: 409,
                        data: Data(#"{"error":"Saved preferences changed","code":"settings-changed"}"#.utf8))
                } else {
                    try await respond(token, method: "POST", path: "/settings/compare", value: original)
                }

                await store.scan(root: chosenFolder, bindChosenLocation: true, keepChosenLocation: true)

                let requests = await ReviewFixtureTransport.shared.requests(token)
                let expected = ["/api/v1/storage/selection", "/api/v1/settings", "/api/v1/settings/compare"]
                #expect(requests.map(\.path) == (conflict ? expected + ["/api/v1/settings"] : expected))
                #expect(store.liveScan.firstScanLocation == .verified(path: "/earlier", identity: "mac1:earlier"))
                #expect(store.error?.contains("Folder protection couldn’t be confirmed") == true)
                #expect(store.busyAction == nil && store.liveScan.command == .idle)
            }
        }
    }

    @Test func protectedScanCannotContinueAfterTheComparisonConnectionIsRetired() async throws {
        try await fixture { store, newer, token, newToken in
            _ = try await prepareProtectedScan(store, token: token, protect: [])
            let saved = Settings(root: "/default", threads: 6, staleDays: 45, largeFile: "5GiB", protect: [chosenFolderRule],
                                 backgroundScans: true, lowSpaceGb: 35)
            try await respond(token, method: "POST", path: "/settings/compare", value: saved)
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "compare")
            let task = Task { await store.scan(root: chosenFolder, bindChosenLocation: true, keepChosenLocation: true) }
            await gate.waitUntilHeld()
            #expect(store.busyAction == "Saving folder protection…")
            store.connection = .ready(newer)
            store.settings = settings("/current")
            store.error = "Current connection message"
            await gate.release()
            await task.value

            let requests = await ReviewFixtureTransport.shared.requests(token)
            #expect(requests.map(\.path) == ["/api/v1/storage/selection", "/api/v1/settings", "/api/v1/settings/compare"])
            #expect(await ReviewFixtureTransport.shared.requests(newToken).isEmpty)
            #expect(store.settings?.root == "/current" && store.error == "Current connection message")
        }
    }

    @Test func protectedScanRequiresCoordinatedSavesAndStopsWhenCleanupOwnsTheRules() async throws {
        for olderEngine in [false, true] {
            try await fixture { store, _, token, _ in
                _ = try await prepareProtectedScan(store, token: token, protect: [])
                if olderEngine {
                    store.engineCapabilities.remove("protected-scan-settings-v1")
                }
                await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/settings/compare", status: 409,
                    data: Data(#"{"error":"Wait for the current cleanup to finish.","code":"cleanup-protection-busy"}"#.utf8))

                #expect(store.supportsKeepingScanFolder == !olderEngine)
                await store.scan(root: chosenFolder, bindChosenLocation: true, keepChosenLocation: true)

                let requests = await ReviewFixtureTransport.shared.requests(token)
                let protectedAttempts = ["/api/v1/storage/selection", "/api/v1/settings", "/api/v1/settings/compare"]
                #expect(requests.map(\.path) == (olderEngine ? [] : protectedAttempts))
                #expect(store.error == (olderEngine ? "Choose a folder with an updated ebb engine before starting a protected scan." :
                    "Wait for the current cleanup to finish."))
                #expect(store.busyAction == nil && store.liveScan.command == .idle)
            }
        }
    }

    @Test func settingsReadsAndSavesCannotPublishAcrossAConnectionChange() async throws {
        for save in [false, true] {
            try await fixture { store, newer, token, _ in
                try await respond(token, method: save ? "POST" : "GET", path: "/settings", value: settings("/old"))
                let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "settings")
                let task = Task { if save { return await store.saveSettings(settings("/old")) }; await store.loadSettings(); return false }
                await gate.waitUntilHeld(); store.connection = .ready(newer); store.settings = settings("/current")
                await gate.release(); let saved = await task.value
                #expect(store.settings?.root == "/current")
                #expect(!saved)
            }
        }
    }
    @Test func realReconnectRetiresAnOutstandingSettingsRead() async throws {
        try await fixture { store, newer, token, newToken in
            try await respond(token, path: "/settings", value: settings("/old"))
            try await respond(newToken, path: "/health", value: Health(ok: true, version: "0.8.23", allowed: true, capabilities: ["review-lifecycle-v1"]))
            try await respond(newToken, path: "/duplicates/current", value: DuplicatesState())
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "settings")
            let task = Task { await store.loadSettings() }
            await gate.waitUntilHeld(); await store.reconnect()
            #expect(store.client === newer)
            store.settings = settings("/current")
            await gate.release(); await task.value
            #expect(store.settings?.root == "/current")
        }
    }
    @Test func oldSettingsErrorsAndCancellationDoNotReplaceCurrentFeedback() async throws {
        for save in [false, true] {
            try await fixture { store, newer, token, _ in
                await ReviewFixtureTransport.shared.respondWith(token, method: save ? "POST" : "GET", path: "/settings", status: 503, data: Data(#"{"error":"Old settings failed"}"#.utf8))
                let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "settings")
                let task = Task { if save { _ = await store.saveSettings(settings("/old")) } else { await store.loadSettings() } }
                await gate.waitUntilHeld(); store.connection = .ready(newer); store.error = "Current message"
                await gate.release(); await task.value
                #expect(store.error == "Current message")
            }
        }
        try await fixture { store, _, token, _ in
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "settings")
            let task = Task { await store.loadSettings() }
            await gate.waitUntilHeld(); task.cancel(); await gate.release(); await task.value
            #expect(store.error == nil)
        }
    }
    @Test func retiredScanAcknowledgementCannotReadOrClearTheNewCommand() async throws {
        try await fixture { store, newer, token, newToken in
            try await respond(token, method: "POST", path: "/scans", value: ScanState(running: true))
            try await respond(token, path: "/status", value: status("retired"))
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "scans")
            let task = Task { await store.scan(root: "/old") }
            await gate.waitUntilHeld(); store.connection = .ready(newer); store.status = status("current")
            store.busyAction = "Starting scan…"; store.liveScan.command = .starting(.full, root: "/current")
            await gate.release(); await task.value
            #expect(store.status?.last?.root == "/current")
            #expect(store.busyAction == "Starting scan…")
            #expect(store.liveScan.command == .starting(.full, root: "/current"))
            #expect(await ReviewFixtureTransport.shared.reads(token).isEmpty)
            #expect(await ReviewFixtureTransport.shared.reads(newToken).isEmpty)
        }
    }
    @Test func retiredScanStatusCannotReplaceTheCurrentSnapshot() async throws {
        try await fixture { store, newer, token, _ in
            try await respond(token, method: "POST", path: "/scans", value: ScanState(running: true))
            try await respond(token, path: "/status", value: status("retired"))
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "status")
            let task = Task { await store.scan(root: "/old") }
            await gate.waitUntilHeld(); store.connection = .ready(newer); store.status = status("current")
            let revision = store.resultsRevision
            await gate.release(); await task.value
            #expect(store.status?.last?.root == "/current")
            #expect(store.resultsRevision == revision)
        }
    }
    @Test func retiredStopCannotMarkOrRefreshTheNewScan() async throws {
        try await fixture { store, newer, token, newToken in
            try await respond(token, method: "DELETE", path: "/scans/current", value: ScanState(running: false))
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "current")
            let task = Task { await store.stopScan() }
            await gate.waitUntilHeld(); store.connection = .ready(newer); store.status = status("current")
            await gate.release(); await task.value
            #expect(!store.liveScan.stopped && !store.liveScan.stopRequested)
            #expect(await ReviewFixtureTransport.shared.reads(newToken).isEmpty)
        }
    }
    @Test func retiredDuplicateStartAndStopCannotReplaceCurrentSearch() async throws {
        for stop in [false, true] {
            try await fixture { store, newer, token, _ in
                try await respond(token, method: stop ? "DELETE" : "POST", path: stop ? "/duplicates/current" : "/duplicates", value: DuplicatesState(stopped: true))
                let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: stop ? "current" : "duplicates")
                let task = Task { if stop { await store.stopDuplicates() } else { await store.findDuplicates(minSize: 1024) } }
                await gate.waitUntilHeld(); store.connection = .ready(newer); store.duplicates = DuplicatesState(running: true)
                store.busyAction = "Current action"
                await gate.release(); await task.value
                #expect(store.duplicateRunning)
                #expect(store.busyAction == "Current action")
            }
        }
    }
    @Test func retiredDuplicateDoneCannotClearCurrentProgressOrCachedPage() async throws {
        try await fixture { store, newer, token, _ in
            try await respond(token, path: "/duplicates", value: DuplicatesState(stopped: true))
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "duplicates")
            let task = Task { try await store.receive(EbbEvent(name: "duplicates.done", data: Data())) }
            await gate.waitUntilHeld(); store.connection = .ready(newer); store.duplicates = DuplicatesState(running: true)
            store.liveOperations.duplicates = DuplicateProgress(phase: "hashing", done: 5, total: 10)
            store.pages.loadedSections.insert(.duplicates)
            await gate.release(); try await task.value
            #expect(store.duplicateRunning)
            #expect(store.liveOperations.duplicates?.done == 5)
            #expect(store.pages.loadedSections.contains(.duplicates))
        }
    }
    @Test func retiredCapabilityReadCannotCreateAPlanOrEnableOldCapabilities() async throws {
        for app in [false, true] {
            try await fixture { store, newer, token, _ in
                try await respond(token, path: "/health", value: Health(ok: true, version: "0.8.23", allowed: true, capabilities: ["verified-duplicate-removal-v1", "selective-app-removal-v1"]))
                let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "health")
                let task = Task {
                    if app { await store.plan(PlanRequest(appPaths: ["/old/App.app"], source: "ui")) }
                    else { await store.plan(PlanRequest(source: "ui", duplicates: .init(resultTime: "old-search", keepPaths: ["/old/keep"]))) }
                }
                await gate.waitUntilHeld(); store.connection = .ready(newer); store.error = "Current message"
                store.supportsVerifiedDuplicateRemoval = false; store.supportsAppRemovalSelection = false
                await gate.release(); await task.value
                #expect(!store.supportsVerifiedDuplicateRemoval && !store.supportsAppRemovalSelection)
                #expect(await ReviewFixtureTransport.shared.writes(token).isEmpty)
                #expect(store.error == "Current message")
            }
        }
    }
    @Test func retiredPlanFailureCannotClearTheCurrentReview() async throws {
        try await fixture { store, newer, token, _ in
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/plans", status: 409, data: Data(#"{"error":"Old copies changed","code":"duplicates-changed"}"#.utf8))
            try await respond(token, path: "/health", value: Health(ok: true, version: "0.8.23", allowed: true, capabilities: ["verified-duplicate-removal-v1"]))
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "plans")
            let task = Task { await store.plan(PlanRequest(source: "ui", duplicates: .init(resultTime: "old-search", keepPaths: ["/old/keep"]))) }
            await gate.waitUntilHeld(); store.connection = .ready(newer)
            store.reviewPlan = Plan(id: "current", created: "", expires: "2100-01-01T00:00:00Z", source: "ui", needsApproval: true)
            await gate.release(); await task.value
            #expect(store.reviewPlan?.id == "current")
            #expect(store.staleDuplicateResultTime == nil)
        }
    }
    @Test func currentDuplicateAndSettingsCommandsStillPublishTheirOutcomes() async throws {
        try await fixture { store, _, token, _ in
            try await respond(token, path: "/settings", value: settings("/loaded")); await store.loadSettings()
            #expect(store.settings?.root == "/loaded")
            try await respond(token, method: "POST", path: "/settings", value: settings("/saved"))
            #expect(await store.saveSettings(settings("/saved")))
            #expect(store.settings?.root == "/saved")
            try await respond(token, method: "POST", path: "/duplicates", value: DuplicatesState(running: true)); await store.findDuplicates(minSize: 1024)
            #expect(store.duplicateRunning && store.busyAction == nil)
            try await respond(token, method: "DELETE", path: "/duplicates/current", value: DuplicatesState(stopped: true)); await store.stopDuplicates()
            #expect(store.duplicates?.stopped == true && store.busyAction == nil)
            await ReviewFixtureTransport.shared.respondWith(token, path: "/settings", status: 503, data: Data(#"{"error":"Current settings read failed"}"#.utf8))
            await store.loadSettings()
            #expect(store.error == "Current settings read failed")
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/settings", status: 503, data: Data(#"{"error":"Current settings save failed"}"#.utf8))
            #expect(await store.saveSettings(settings("/not-saved")) == false)
            #expect(store.error == "Current settings save failed" && store.settings?.root == "/saved")
        }
    }
    @Test func stoppingRetiresACommandBeforeItsHeldResponseArrives() async throws {
        try await fixture { store, newer, token, _ in
            try await respond(token, method: "POST", path: "/scans", value: ScanState(running: true))
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "scans")
            let task = Task { await store.scan(root: "/old") }
            await gate.waitUntilHeld(); await store.stop()
            #expect(store.client == nil && store.busyAction == nil && store.liveScan.command == .idle)
            store.connection = .ready(newer); store.status = status("current"); store.busyAction = "Current action"
            await gate.release(); await task.value
            #expect(store.status?.last?.root == "/current" && store.busyAction == "Current action")
            #expect(await ReviewFixtureTransport.shared.reads(token).isEmpty)
        }
    }
    @Test func retiredEventSourcesCannotPublishProgressOrTriggerCurrentReads() async throws {
        try await fixture { store, newer, _, newToken in
            let old = try #require(store.client); store.connection = .ready(newer)
            store.progress = Progress(files: 5)
            store.liveOperations.duplicates = DuplicateProgress(phase: "hashing", done: 5, total: 10)
            let revision = store.resultsRevision
            for event in [EbbEvent(name: "scan.progress", data: Data(#"{"files":99}"#.utf8)), EbbEvent(name: "duplicates.progress", data: Data(#"{"phase":"hashing","done":99,"total":100}"#.utf8)), EbbEvent(name: "scan.done", data: Data()), EbbEvent(name: "plans.changed", data: Data()), EbbEvent(name: "protection.changed", data: Data())] {
                try await store.receive(event, from: old)
            }
            #expect(store.progress?.files == 5 && store.liveOperations.duplicates?.done == 5)
            #expect(store.resultsRevision == revision)
            #expect(await ReviewFixtureTransport.shared.reads(newToken).isEmpty)
        }
    }

    @Test func protectionEventRetiresTheBrowseCacheWithoutDroppingSelectedPaths() async throws {
        try await fixture { store, _, _, _ in
            store.pages.folderOrder = [.init(path: "/old")]
            store.pages.loadedSections.insert(.explore)
            store.selectedPaths = ["/old/keep"]
            let revision = store.resultsRevision
            let owner = try #require(store.client)

            try await store.receive(EbbEvent(name: "protection.changed", data: Data()), from: owner)

            #expect(store.resultsRevision == revision + 1)
            #expect(store.pages.folderOrder.isEmpty && !store.pages.loadedSections.contains(.explore))
            #expect(store.selectedPaths == ["/old/keep"])
        }
    }
    @Test func changedDuplicateApprovalRetiresOnlyItsOriginalSearch() async throws {
        for currentTime in ["original", "newer"] {
            try await fixture { store, _, token, _ in
                let plan = Plan(id: "changed-copies", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                                duplicateKeepPaths: ["/old/keeper"], duplicateResultTime: "original")
                store.duplicates = .init(result: .init(root: "/old", time: currentTime))
                store.reviews = [PendingReview(plan: plan)]
                await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/plans/changed-copies/approve",
                    status: 409, data: Data(#"{"error":"A reviewed file changed","code":"duplicates-changed"}"#.utf8))
                do {
                    _ = try await store.execute(plan, approveOnly: false)
                    Issue.record("Changed copies received approval")
                } catch EbbClientError.http(409, _, let code) {
                    #expect(code == "duplicates-changed")
                }
                #expect(store.reviews.isEmpty && store.rejectedPreparedReviews[plan.id] != nil)
                #expect(store.staleDuplicateResultTime == (currentTime == "original" ? "original" : nil))
                let requests = await ReviewFixtureTransport.shared.requests(token)
                #expect(!requests.contains { $0.path.hasSuffix("/execute") })
            }
        }
    }
    @Test func cancelledCommandsDoNotPublishErrorsAndReleaseTheirOwnBusyState() async throws {
        for action in ["scan", "stop-scan", "duplicates", "stop-duplicates", "plan"] {
            try await fixture { store, _, token, _ in
                let path = action == "scan" ? "/scans" : action == "stop-scan" ? "/scans/current" : action == "duplicates" ? "/duplicates" : action == "stop-duplicates" ? "/duplicates/current" : "/plans"
                await ReviewFixtureTransport.shared.respondWith(token, method: action.hasPrefix("stop-") ? "DELETE" : "POST", path: path, status: 503, data: Data(#"{"error":"Cancelled fixture"}"#.utf8))
                let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: String(path.split(separator: "/").last!))
                let task = Task {
                    switch action {
                    case "scan": await store.scan()
                    case "stop-scan": await store.stopScan()
                    case "duplicates": await store.findDuplicates(minSize: 1024)
                    case "stop-duplicates": await store.stopDuplicates()
                    default: await store.plan(PlanRequest(source: "ui"))
                    }
                }
                await gate.waitUntilHeld(); task.cancel(); await gate.release(); await task.value
                #expect(store.error == nil && store.busyAction == nil && store.liveScan.command == .idle)
            }
        }
    }
    @Test func olderSettingsReadCannotOverwriteALaterSaveOnTheSameConnection() async throws {
        for page in [false, true] {
            for fails in [false, true] {
                try await fixture { store, _, token, _ in
                    if fails { await ReviewFixtureTransport.shared.respondWith(token, path: "/settings", status: 503, data: Data(#"{"error":"Retired read failed"}"#.utf8)) }
                    else { try await respond(token, path: "/settings", value: settings("/before-save")) }
                    try await respond(token, method: "POST", path: "/settings", value: settings("/saved"))
                    let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "settings")
                    if page { store.section = .settings }
                    let read = Task { if page { await store.load() } else { await store.loadSettings() } }
                    await gate.waitUntilHeld()
                    #expect(await store.saveSettings(settings("/saved")))
                    #expect(store.settings?.root == "/saved")
                    await gate.release(); await read.value
                    #expect(store.settings?.root == "/saved" && store.error == nil)
                }
            }
        }
    }
    @Test func aReadDuringSaveDoesNotRetireTheSuccessfulWrite() async throws {
        try await fixture { store, _, token, _ in
            try await respond(token, path: "/settings", value: settings("/before-save"))
            try await respond(token, method: "POST", path: "/settings", value: settings("/saved"))
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "settings")
            let write = Task { await store.saveSettings(settings("/saved")) }
            await gate.waitUntilHeld(); await store.loadSettings()
            await gate.release()
            #expect(await write.value)
            #expect(store.settings?.root == "/saved")
        }
    }
}
