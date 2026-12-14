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
        store.engineCapabilities.insert("reviewed-restore-v1")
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

    @Test(arguments: ["matched", "different-identifier", "left-history"])
    func restoringAnAppOnlySelectsItsVerifiedInstallationInTheOriginatingLibrary(_ change: String) async throws {
        try await fixture { store, _, token, _ in
            let client = try #require(store.client)
            let original = ApplicationMetadata(name: "Harbor Studio", bundleId: "example.harbor.studio", path: "/Applications/Studio.app")
            let preview = ApplicationMetadata(name: original.name, bundleId: "example.harbor.preview", path: "/Applications/Preview.app")
            let observed = change == "different-identifier"
                ? ApplicationMetadata(name: original.name, bundleId: "example.replacement", path: original.path) : original
            let bundle = EbbCore.Operation(id: "app", planId: "review", path: original.path, action: "trash", time: operation.time,
                result: "done", trashUrl: "/.Trash/Studio.app", trashIdentity: "fixture",
                appContext: .init(name: original.name, role: "application", identifier: original.bundleId))
            store.section = .apps
            store.appsState.replaceCatalogue(.init(apps: [preview], complete: true))
            store.appsState.selectedPath = preview.path
            let transport = ReviewFixtureTransport.shared
            await transport.setOperations(token, operations: [bundle])
            let catalogue = ApplicationCatalogue(apps: [preview, observed], complete: true)
            await transport.respondWith(token, method: "POST", path: "/apps/catalogue", data: try JSONEncoder().encode(catalogue))
            #expect(store.openCleanupHistory(for: .init(planId: bundle.planId, ops: [bundle]), from: client))
            await store.operationHistory.load(client: client, paged: false)
            let receipt = try #require(store.operationHistory.selection)
            if change == "left-history" {
                let gate = await transport.hold(token, endpoint: "catalogue")
                let task = Task { await store.restoreReceipt(receipt, from: client) }
                await gate.waitUntilHeld()
                store.section = .overview
                await gate.release()
                await task.value
            } else {
                await store.restoreReceipt(receipt, from: client)
                store.section = .apps
            }
            #expect(store.appsState.selectedPath == (change == "matched" ? original.path : preview.path))
            #expect(await transport.writes(token).contains("undo"))
        }
    }
    @Test func acceptedRestoreFollowsTheSelectedReceiptWhenHistoryReturnsFirst() async throws {
        try await fixture { store, _, token, _ in
            let client = try #require(store.client)
            await ReviewFixtureTransport.shared.setOperations(token, operations: [operation])
            #expect(store.operationHistory.showResult(.init(planId: operation.planId, ops: [operation]), client: client))
            await store.operationHistory.load(client: client, paged: false)
            store.operationHistory.filter = .restorable
            store.operationHistory.query = "Archive"
            let original = try #require(store.operationHistory.selection)
            let revealRequest = store.operationHistory.selectionRevealRequest
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "undo")
            let restore = Task { await store.restoreReceipt(original, from: client) }
            await gate.waitUntilHeld()
            #expect(store.operationHistory.restoring == original.operation)
            let reversal = EbbCore.Operation(id: "undo-" + operation.id, planId: operation.planId, path: operation.path,
                action: "undo", time: "2026-11-14T10:01:00Z", bytes: operation.bytes, result: "done")
            await ReviewFixtureTransport.shared.setOperations(token, operations: [reversal, operation])
            await store.operationHistory.load(client: client, paged: false)
            #expect(store.operationHistory.selectedID == operation.id && store.operationHistory.selection == nil)
            await gate.release()
            await restore.value
            #expect(store.operationHistory.selection?.restored == true && store.operationHistory.restoring == nil)
            #expect(store.operationHistory.filter == .restored)
            #expect(store.operationHistory.selection?.operation == operation)
            #expect(store.operationHistory.query == "Archive" && store.operationHistory.resultPlanID == operation.planId)
            #expect(store.operationHistory.selectionRevealRequest != revealRequest)
            #expect(!store.operationHistory.canRestore(original, client: client))
            await store.restoreReceipt(original, from: client)
            #expect(await ReviewFixtureTransport.shared.writes(token) == ["undo"])
        }
    }

    @Test func aCompletedRestoreDoesNotReplaceALaterReceiptFilterOrWorkspaceVisit() async throws {
        for change in ["receipt", "filter", "visit"] {
            try await fixture { store, _, token, _ in
                let client = try #require(store.client)
                let history = store.operationHistory
                let second = OperationHistoryFixture.operation("other")
                await ReviewFixtureTransport.shared.setOperations(token, operations: [operation, second])
                await history.load(client: client, paged: false)
                history.filter = .restorable
                let receipt = try #require(history.selection)
                let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "undo")
                let restoring = Task { await store.restoreReceipt(receipt, from: client) }
                await gate.waitUntilHeld()
                switch change {
                case "receipt": history.selectReceipt(second.id)
                case "filter": history.filter = .all
                default:
                    store.section = .overview
                    store.section = .activity
                }
                await gate.release()
                await restoring.value

                #expect(history.filter == (change == "filter" ? .all : .restorable))
                #expect(history.selectedID == (change == "receipt" ? second.id : receipt.id))
                #expect(history.selectionRevealRequest == nil)
                #expect(!history.canRestore(receipt, client: client))
                #expect(await ReviewFixtureTransport.shared.writes(token) == ["undo"])
            }
        }
    }

    @Test func aRestoreRefusalStaysOnTheReceiptAndAnOldSelectionCannotRetryIt() async throws {
        try await fixture { store, newer, token, _ in
            let client = try #require(store.client)
            let other = OperationHistoryFixture.operation("other")
            await ReviewFixtureTransport.shared.setOperations(token, operations: [operation, other])
            await store.operationHistory.load(client: client, paged: false)
            store.operationHistory.filter = .restorable
            let original = try #require(store.operationHistory.selection)
            await ReviewFixtureTransport.shared.failWrites(token, message: "Destination already exists")
            await store.restoreReceipt(original, from: client)
            #expect(store.operationHistory.restoreFailure?.operation == original.operation)
            #expect(store.operationHistory.restoreFailure?.message == "Destination already exists")
            #expect(store.operationHistory.filter == .restorable)
            #expect(store.error == nil && store.operationHistory.selection?.canRestore == true)
            store.operationHistory.selectedID = other.id
            await store.restoreReceipt(original, from: client)
            store.connection = .ready(newer)
            await store.restoreReceipt(original, from: client)
            #expect(await ReviewFixtureTransport.shared.writes(token) == ["undo"])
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

extension RestoreConnectionTests {
    private func item(_ id: String, _ path: String, plan: String = "plan", action: String = "trash") -> EbbCore.Operation {
        .init(id: id, planId: plan, path: path, action: action, time: operation.time, result: "done",
              trashUrl: "/SampleDisk/.Trash/" + id, trashIdentity: "fixture-" + id)
    }

    @Test func planScopeRequiresUniqueRecordsAndDestinationsAndRestoresParentsFirst() throws {
        let history = OperationHistoryState()
        history.operations = [
            item("child", "/Disk/Dir/File"), item("parent", "/Disk/Dir"),
            item("outside", "/Disk/Other", plan: "other"), item("gone", "/Disk/Gone", action: "delete"),
            item("a", "/Disk/Photo"), item("b", "/Disk/photo"), item("bad", "/Disk/../Outside"),
            item("twice", "/Disk/One"), item("twice", "/Disk/Two"), item("back", "/Disk/Back"),
            item("undo-back", "/Disk/Back", action: "undo")
        ]
        let scope = try #require(history.planRestore(for: "plan"))
        #expect(scope.eligible.map(\.id) == ["parent", "child"])
        #expect(scope.excluded.filter { $0.reason == .sharedLocation }.count == 2)
        #expect(scope.excluded.filter { $0.reason == .unverified }.count == 2)
        #expect(scope.excluded.contains { $0.reason == .restored })
        #expect(scope.excluded.contains { $0.reason == .permanent })
        #expect(history.planRestore(for: "") == nil)
    }

    @Test func restoreSendsOnlyCheckedRecordsAndRequiresExplicitHelperSelection() async throws {
        try await fixture { store, _, token, _ in
            let client = try #require(store.client)
            let helper = EbbCore.Operation(id: "helper", planId: "plan", path: "/SampleDisk/worker.plist",
                action: "trash", time: operation.time, result: "done", trashUrl: "/SampleDisk/.Trash/worker.plist",
                trashIdentity: "fixture-helper", appContext: .init(name: "Sample", role: "helper", serviceLabel: "test.worker"))
            let transport = ReviewFixtureTransport.shared
            await transport.setOperations(token, operations: [operation, helper, item("cache", "/SampleDisk/Cache")])
            await store.operationHistory.load(client: client, paged: false)
            let scope = try #require(store.operationHistory.planRestore(for: "plan"))
            #expect(scope.initialSelection == ["receipt", "cache"])
            #expect(scope.selectedReceipts(["helper"]).map(\.id) == ["helper"])
            await store.restorePlanReceipts(scope, selecting: [], from: client)
            await store.restorePlanReceipts(scope, selecting: ["receipt", "unknown"], from: client)
            #expect(await transport.writes(token).isEmpty)
            await store.restorePlanReceipts(scope, selecting: ["receipt"], from: client)
            #expect(await transport.writes(token) == ["restore-reviewed"])
            #expect(store.operationHistory.planRestoreRun?.items.map(\.id) == ["receipt"])
            #expect(store.operationHistory.planRestore(for: "plan")?.eligible.map(\.id) == ["helper", "cache"])
        }
    }

    @Test(arguments: [400, 503])
    func planRestoreContinuesOnlyPastAnIndividualRefusal(_ status: Int) async throws {
        try await fixture { store, _, token, _ in
            let client = try #require(store.client)
            let history = store.operationHistory
            let second = item("second", "/SampleDisk/Second")
            let transport = ReviewFixtureTransport.shared
            await transport.setOperations(token, operations: [operation, second])
            await transport.respondWith(token, method: "POST", path: "/ops/receipt/restore-reviewed", status: status,
                                        data: Data(#"{"error":"Destination occupied"}"#.utf8))
            await history.load(client: client, paged: false)
            let scope = try #require(history.planRestore(for: "plan"))
            await store.restorePlanReceipts(scope, selecting: scope.initialSelection, from: client)
            let run = try #require(history.planRestoreRun)
            #expect(run.finished && run.failedCount == 1)
            #expect(run.restoredCount == (status == 400 ? 1 : 0))
            #expect(run.untriedCount == (status == 400 ? 0 : 1))
            #expect(await transport.writes(token).count == run.attempted)
            let writes = await transport.requests(token).filter { $0.method == "POST" }
            let reviewed = try writes.map { try JSONDecoder().decode(EbbCore.Operation.self, from: $0.body) }
            #expect(reviewed == Array(scope.eligible.prefix(run.attempted)).map(\.operation))
            #expect(history.planRestore(for: "plan")?.eligible.count == 2 - run.restoredCount)
            #expect(store.busyAction == nil)
        }
    }

    @Test(arguments: ["scan-running", "searching", "cleaning", "operation-busy", "history-changed"])
    func aConflictDuringRestorePreservesProgressAndStopsFurtherWrites(_ code: String) async throws {
        try await fixture { store, _, token, _ in
            let client = try #require(store.client)
            let history = store.operationHistory
            let transport = ReviewFixtureTransport.shared
            let items = [operation, item("second", "/SampleDisk/Second"), item("third", "/SampleDisk/Third")]
            await transport.setOperations(token, operations: items)
            await history.load(client: client, paged: false)
            let scope = try #require(history.planRestore(for: "plan"))
            try #require(scope.eligible.count == 3)
            let blocked = scope.eligible[1].id
            let data = try JSONSerialization.data(withJSONObject: ["code": code, "error": "Conflict"])
            await transport.respondWith(token, method: "POST", path: "/ops/\(blocked)/restore-reviewed", status: 409, data: data)
            await store.restorePlanReceipts(scope, selecting: scope.initialSelection, from: client)
            let run = try #require(history.planRestoreRun)
            #expect(run.finished && run.restoredCount == 1 && run.failedCount == 1 && run.untriedCount == 1)
            #expect(run.stopReason?.contains(code == "history-changed" ? "cleanup changed" : "ebb is busy") == true)
            #expect(await transport.writes(token) == ["restore-reviewed", "restore-reviewed"])
            #expect(history.planRestore(for: "plan")?.eligible.map(\.id) == scope.eligible.dropFirst().map(\.id))
            #expect(store.busyAction == nil)
        }
    }

    @Test func stoppingAPlanRecordsTheInFlightSuccessAndLeavesTheNextItemUntouched() async throws {
        try await fixture { store, _, token, _ in
            let client = try #require(store.client)
            let history = store.operationHistory
            let transport = ReviewFixtureTransport.shared
            await transport.setOperations(token, operations: [operation, item("second", "/SampleDisk/Second")])
            await history.load(client: client, paged: false)
            let scope = try #require(history.planRestore(for: "plan"))
            let gate = await transport.hold(token, endpoint: "restore-reviewed")
            let task = Task { await store.restorePlanReceipts(scope, selecting: scope.initialSelection, from: client) }
            await gate.waitUntilHeld()
            history.requestPlanRestoreStop()
            await gate.release()
            await task.value
            let run = try #require(history.planRestoreRun)
            #expect(run.finished && run.restoredCount == 1 && run.untriedCount == 1)
            #expect(history.planRestore(for: "plan")?.eligible.map(\.id) == ["second"])
            #expect(await transport.writes(token) == ["restore-reviewed"])
        }
    }

    @Test func aReviewedRestoreNeverExpandsOrCrossesConnections() async throws {
        try await fixture { store, newer, token, newToken in
            let client = try #require(store.client)
            let history = store.operationHistory
            let transport = ReviewFixtureTransport.shared
            await transport.setOperations(token, operations: [operation])
            await history.load(client: client, paged: false)
            let preview = try #require(history.planRestore(for: "plan"))
            history.operations.append(item("second", "/SampleDisk/Second"))
            await store.restorePlanReceipts(preview, selecting: preview.initialSelection, from: client)
            #expect(await transport.writes(token).isEmpty)
            let scope = try #require(history.planRestore(for: "plan"))
            let gate = await transport.hold(token, endpoint: "restore-reviewed")
            let task = Task { await store.restorePlanReceipts(scope, selecting: scope.initialSelection, from: client) }
            await gate.waitUntilHeld()
            store.connection = .ready(newer)
            let revision = store.resultsRevision
            await gate.release()
            await task.value
            #expect(await transport.writes(token) == ["restore-reviewed"])
            #expect(await transport.writes(newToken).isEmpty)
            #expect(store.resultsRevision == revision)
        }
    }
}
