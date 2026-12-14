import EbbCore
import Foundation
import Testing
@testable import EbbDesktop

@MainActor
struct OperationHistoryStateTests {
    private func fixture(_ body: (OperationHistoryState, EbbClient, String) async throws -> Void) async throws {
        let token = "operation-pages-" + UUID().uuidString
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config); defer { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        do { try await body(OperationHistoryState(), client, token) }
        catch { await ReviewFixtureTransport.shared.unregister(token); throw error }
        await ReviewFixtureTransport.shared.unregister(token)
    }
    @Test func filteredReceiptsTrackReplacementsAndRestoreChanges() {
        let state = OperationHistoryState()
        let original = OperationHistoryFixture.operation("a")
        state.operations = [original]
        state.query = "Archive-a"
        #expect(state.listing.first?.canRestore == true)
        state.filter = .attention
        #expect(state.listing.isEmpty)
        state.operations = [OperationHistoryFixture.operation("a", result: "failed")]
        #expect(state.listing.first?.statusTitle == "Failed")
        state.filter = .all
        state.query = "Restored"
        #expect(state.listing.isEmpty)
        state.operations = [OperationHistoryFixture.operation("undo-a", action: "undo"), original]
        #expect(state.listing.map(\.id) == ["undo-a", "a"])
        #expect(state.listing.last?.canRestore == false)
    }

    @Test func olderPagesAccumulateWithoutThe500ReceiptCutoffAndDeduplicate() async throws {
        try await fixture { state, client, token in
            let newest = (500..<800).reversed().map { OperationHistoryFixture.operation("\($0)") }
            let older = (0..<501).reversed().map { OperationHistoryFixture.operation("\($0)") }
            await ReviewFixtureTransport.shared.setOperationPages(token, pages: ["": .init(ops: newest, nextCursor: "older + / ?&", source: "log"), "older + / ?&": .init(ops: older, source: "log")])
            await state.load(client: client, paged: true)
            #expect(state.operations.count == 300 && state.nextCursor != nil)
            state.selectedID = "777"
            await state.load(client: client, paged: true, older: true)
            #expect(state.operations.count == 800 && state.operations.last?.id == "0")
            #expect(state.selectedID == "777" && state.nextCursor == nil)
            #expect(await ReviewFixtureTransport.shared.reads(token).contains("page:older + / ?&"))
        }
    }
    @Test func aResultSelectsItsOwnReceiptAndReturningRestoresThePreviousHistoryView() async throws {
        try await fixture { state, client, token in
            let unrelated = OperationHistoryFixture.operation("old", result: "failed", planID: "older-review")
            let first = OperationHistoryFixture.operation("reviewed")
            let second = OperationHistoryFixture.operation("reviewed-failed", result: "failed")
            await ReviewFixtureTransport.shared.setOperations(token, operations: [unrelated])
            await state.load(client: client, paged: false)
            state.filter = .attention
            state.query = "Archive-old"
            state.selectedID = unrelated.id
            let originalContext = state.contextKey
            state.position = 61
            state.positionContext = originalContext

            state.showResult(.init(planId: first.planId, ops: [first, second]), client: client)
            #expect(state.listing.isEmpty && state.selection == nil && state.pendingResultOperation == first)
            await ReviewFixtureTransport.shared.setOperations(token, operations: [second, unrelated, first])
            await state.load(client: client, paged: false)
            #expect(state.listing.map(\.id) == [second.id, first.id])
            #expect(state.selection?.id == first.id)
            let selected = try #require(state.selection)
            #expect(state.canRestore(selected, client: client))

            state.showAllHistory()
            #expect(state.contextKey == originalContext && state.positionContext == originalContext && state.position == 61)
            #expect(state.query == "Archive-old" && state.filter == .attention && state.selection?.id == unrelated.id)
            #expect(!state.canRestore(selected, client: client))
        }
    }

    @Test func aScopedCleanupShowsOneRestoredItemWithBothEventsAvailable() async throws {
        try await fixture { state, client, token in
            let original = OperationHistoryFixture.operation("restored")
            let restore = EbbCore.Operation(id: "undo-" + original.id, planId: original.planId, path: original.path,
                action: "undo", time: "2026-11-14T12:15:00Z", bytes: original.bytes, result: "done")
            await ReviewFixtureTransport.shared.setOperationPages(token, pages: [
                "": .init(ops: [restore], nextCursor: "older", source: "log"),
                "older": .init(ops: [original], source: "log")
            ])
            await state.load(client: client, paged: true)
            #expect(state.showResult(.init(planId: original.planId, ops: [original]), client: client))
            #expect(state.listing.map(\.id) == [restore.id])
            state.selectReceipt(restore.id)
            await state.load(client: client, paged: true, older: true)

            #expect(state.operations == [restore, original])
            #expect(state.listing.map(\.id) == [original.id])
            let receipt = try #require(state.selection)
            #expect(receipt.operation == original && receipt.restoredAt == restore.time && receipt.restored)
            #expect(!state.canRestore(receipt, client: client))
            state.query = "Put back"
            state.filter = .restored
            #expect(state.listing == [receipt])

            state.showAllHistory()
            #expect(state.listing.map(\.id) == [restore.id, original.id])
            state.query = "Put back"
            #expect(state.listing.map(\.id) == [restore.id])
        }
    }

    @Test func scopedCleanupKeepsUnmatchedAndWarningReceiptsVisible() async throws {
        try await fixture { state, client, token in
            let original = OperationHistoryFixture.operation("warning")
            let warning = OperationHistoryFixture.operation("undo-warning", action: "undo", logError: "History not saved")
            let differentFile = OperationHistoryFixture.operation("different")
            let unverified = EbbCore.Operation(id: "undo-" + differentFile.id, planId: differentFile.planId,
                path: original.path, action: "undo", time: original.time, bytes: original.bytes, result: "done")
            let records = [unverified, warning, original, differentFile]
            await ReviewFixtureTransport.shared.setOperations(token, operations: records)
            await state.load(client: client, paged: false)
            #expect(state.showResult(.init(planId: original.planId, ops: [original, differentFile]), client: client))
            #expect(state.listing.map(\.id) == records.map(\.id))
            #expect(state.listing.allSatisfy { $0.restoredAt == nil })
            state.filter = .attention
            #expect(state.listing.map(\.id) == [warning.id])
        }
    }
    @Test func permanentCleanupOpensItsSavedRemainderAndKeepsUnrelatedHistoryOut() async throws {
        try await fixture { state, client, token in
            let unrelated = OperationHistoryFixture.operation("older", planID: "older-review")
            let deleted = OperationHistoryFixture.operation("deleted", action: "delete")
            let remainder = EbbCore.Operation(id: "interrupted", planId: deleted.planId,
                path: "/SampleDisk/cache", action: "delete", time: deleted.time, result: "failed",
                retainedPath: "/SampleDisk/.ebb-delete-aabbccddeeff")
            let unsaved = OperationHistoryFixture.operation("unsaved", action: "delete", logError: "Could not save")
            await ReviewFixtureTransport.shared.setOperations(token, operations: [unrelated])
            await state.load(client: client, paged: false)
            state.query = "Archive-older"
            state.selectedID = unrelated.id

            #expect(!state.showResult(.init(planId: deleted.planId, ops: [unsaved, unrelated]), client: client))
            #expect(state.resultPlanID == nil && state.selection?.id == unrelated.id)
            #expect(state.showResult(.init(planId: deleted.planId, ops: [deleted, remainder, unsaved]), client: client))
            #expect(state.selection == nil && state.pendingResultOperation == remainder)

            await ReviewFixtureTransport.shared.setOperations(token, operations: [remainder, unrelated, deleted])
            await state.load(client: client, paged: false)
            #expect(state.listing.map(\.id) == [remainder.id, deleted.id])
            let selected = try #require(state.selection)
            #expect(!state.canRestore(selected, client: client))
            state.query = "aabbccddeeff"
            #expect(state.listing.map(\.id) == [remainder.id])
            state.query = "archive-older"
            #expect(state.listing.isEmpty)
            state.showAllHistory()
            #expect(state.query == "Archive-older" && state.selection?.id == unrelated.id)
        }
    }

    @Test func completedPermanentCleanupCanOpenHistoryWithoutARestoreAction() {
        let deleted = OperationHistoryFixture.operation("permanent", action: "delete")
        let result = PlanResult(planId: deleted.planId, ops: [deleted])
        let receipt = OperationReceipt.preferredResult(in: result)
        #expect(receipt?.id == deleted.id && receipt?.canRestore == false)
    }
    @Test func theResultShortcutWaitsForItsExactReceiptAcrossHistoryPages() async throws {
        try await fixture { state, client, token in
            let intended = OperationHistoryFixture.operation("restorable")
            let newer = OperationHistoryFixture.operation("newer", action: "delete")
            await ReviewFixtureTransport.shared.setOperationPages(token, pages: [
                "": .init(ops: [newer], nextCursor: "older", source: "log"),
                "older": .init(ops: [intended], source: "log")
            ])
            #expect(state.showResult(.init(planId: intended.planId, ops: [intended, newer]), client: client))
            await state.load(client: client, paged: true)
            #expect(state.listing.map(\.id) == [newer.id])
            #expect(state.selection == nil && state.pendingResultOperation == intended)
            await state.load(client: client, paged: true, older: true)
            #expect(state.selection?.operation == intended && state.pendingResultOperation == nil)

            let reusedID = OperationHistoryFixture.operation(intended.id, identity: "replacement")
            await ReviewFixtureTransport.shared.setOperationPages(token, pages: [
                "": .init(ops: [newer, reusedID], source: "replacement-log")
            ])
            await state.load(client: client, paged: true)
            #expect(state.selection == nil && state.pendingResultOperation == intended)
            state.selectReceipt(newer.id)
            #expect(state.selection?.operation == newer && state.pendingResultOperation == nil)
        }
    }

    @Test func anExplicitResultRowKeepsItsScopeEvenWhenAnotherReceiptIsPreferred() async throws {
        try await fixture { state, client, token in
            let north = EbbCore.Operation(id: "north", planId: "same-review", path: "/SampleDisk/North/Archive.data",
                action: "trash", time: "2026-11-27T00:00:00Z", result: "done", trashUrl: "/FixtureTrash/North/archive", trashIdentity: "north-file")
            let south = EbbCore.Operation(id: "south", planId: north.planId, path: "/SampleDisk/South/Archive.data",
                action: "trash", time: north.time, result: "done", trashUrl: "/FixtureTrash/South/archive", trashIdentity: "south-file")
            let unsaved = OperationHistoryFixture.operation("unsaved", logError: "Store unavailable", planID: north.planId)
            let unrelated = OperationHistoryFixture.operation("unrelated")
            let result = PlanResult(planId: north.planId, ops: [north, south, unsaved, unrelated])
            #expect(OperationReceipt.preferredResult(in: result)?.operation == south)
            await ReviewFixtureTransport.shared.setOperationPages(token, pages: [
                "": .init(ops: [south], nextCursor: "older", source: "log"),
                "older": .init(ops: [north], source: "log")
            ])
            #expect(state.showResult(result, selecting: north, client: client))
            let request = try #require(state.selectionRevealRequest)
            await state.load(client: client, paged: true)
            #expect(state.selection == nil && state.pendingResultOperation == north)
            #expect(!state.showResult(result, selecting: unsaved, client: client))
            #expect(!state.showResult(result, selecting: unrelated, client: client))
            #expect(!state.showResult(.init(planId: result.planId, ops: [south]), selecting: north, client: client))
            #expect(state.selectionRevealRequest == request && state.pendingResultOperation == north)

            await state.load(client: client, paged: true, older: true)
            let receipt = try #require(state.selection)
            #expect(receipt.operation == north && state.canRestore(receipt, client: client))
            #expect(state.showResult(result, selecting: south, client: client))
            #expect(state.selectionRevealRequest != request && state.selection?.operation == south)
            #expect(!state.canRestore(receipt, client: client))
        }
    }
    @Test func refreshReadsUntilThePreviouslyLoadedTailAndKeepsSelection() async throws {
        try await fixture { state, client, token in
            await ReviewFixtureTransport.shared.setOperationPages(token, pages: ["": .init(ops: [OperationHistoryFixture.operation("b")], nextCursor: "old", source: "log"), "old": .init(ops: [OperationHistoryFixture.operation("a")], source: "log")])
            await state.load(client: client, paged: true); await state.load(client: client, paged: true, older: true); state.selectedID = "a"
            await ReviewFixtureTransport.shared.setOperationPages(token, pages: ["": .init(ops: [OperationHistoryFixture.operation("new")], nextCursor: "middle", source: "log"), "middle": .init(ops: [OperationHistoryFixture.operation("b")], nextCursor: "tail", source: "log"), "tail": .init(ops: [OperationHistoryFixture.operation("a")], source: "log")])
            await state.load(client: client, paged: true)
            #expect(state.operations.map(\.id) == ["new", "b", "a"] && state.selectedID == "a")
        }
    }
    @Test func olderFailureKeepsLoadedReceiptsAndRequiresRefreshForAChangedLog() async throws {
        try await fixture { state, client, token in
            await ReviewFixtureTransport.shared.setOperationPages(token, pages: ["": .init(ops: [OperationHistoryFixture.operation("a")], nextCursor: "older", source: "log")], failures: ["older": 409])
            await state.load(client: client, paged: true); await state.load(client: client, paged: true, older: true)
            #expect(state.operations.map(\.id) == ["a"] && state.nextCursor == "older")
            guard case .failed(_, needsRefresh: true) = state.phase else { Issue.record("stale page must request refresh"); return }
            let reads = await ReviewFixtureTransport.shared.reads(token)
            await state.load(client: client, paged: true, older: true)
            #expect(await ReviewFixtureTransport.shared.reads(token) == reads)
        }
    }
    @Test func legacyEngineReadsItsSupportedEndpointAndDisclosesTheLimit() async throws {
        try await fixture { state, client, token in
            await ReviewFixtureTransport.shared.setOperations(token, operations: (0..<500).map { OperationHistoryFixture.operation("\($0)") })
            await state.load(client: client, paged: false)
            #expect(state.operations.count == 500 && state.legacyLimited && state.nextCursor == nil)
            #expect(await ReviewFixtureTransport.shared.reads(token) == ["ops"])
            let oldContext = state.contextKey
            let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReviewURLProtocol.self]
            let session = URLSession(configuration: config); defer { session.invalidateAndCancel() }
            let replacement = try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
            await state.load(client: replacement, paged: false)
            #expect(state.contextKey != oldContext && state.operations.count == 500)
        }
    }
    @Test func oldCancelledPageCannotReplaceANewerConnectionOrItsSelection() async throws {
        try await fixture { state, old, token in
            await ReviewFixtureTransport.shared.setOperationPages(token, pages: ["": .init(ops: [OperationHistoryFixture.operation("old")], source: "old")])
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "page")
            let task = Task { await state.load(client: old, paged: true) }; await gate.waitUntilHeld()
            let second = token + "-new"; await ReviewFixtureTransport.shared.register(second, reviews: [])
            await ReviewFixtureTransport.shared.setOperationPages(second, pages: ["": .init(ops: [OperationHistoryFixture.operation("new")], source: "new")])
            let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReviewURLProtocol.self]
            let session = URLSession(configuration: config); defer { session.invalidateAndCancel() }
            let client = try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: second, session: session)
            await state.load(client: client, paged: true)
            await gate.release(); await task.value
            #expect(state.operations.map(\.id) == ["new"] && state.selectedID == "new" && state.phase == .idle)
            await ReviewFixtureTransport.shared.unregister(second)
        }
    }
    @Test func cancellationDoesNotPublishAnErrorAndRepeatedCursorCannotLoop() async throws {
        try await fixture { state, client, token in
            await ReviewFixtureTransport.shared.setOperationPages(token, pages: ["": .init(ops: [OperationHistoryFixture.operation("a")], source: "log")])
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "page")
            let task = Task { await state.load(client: client, paged: true) }; await gate.waitUntilHeld(); task.cancel(); await gate.release(); await task.value
            #expect(state.operations.isEmpty && state.phase == .idle)
            await state.load(client: client, paged: true)
            await ReviewFixtureTransport.shared.setOperationPages(token, pages: ["": .init(ops: [OperationHistoryFixture.operation("b")], nextCursor: "repeat", source: "log"), "repeat": .init(ops: [OperationHistoryFixture.operation("b")], nextCursor: "repeat", source: "log")])
            await state.load(client: client, paged: true)
            #expect(state.phase.isFailure && state.operations.map(\.id) == ["a"])
        }
    }
    @Test func stoppingTheStoreCancelsAStandaloneOlderPageRequest() async throws {
        try await fixture { _, client, token in
            await ReviewFixtureTransport.shared.setOperationPages(token, pages: ["": .init(ops: [OperationHistoryFixture.operation("a")], nextCursor: "old", source: "log"), "old": .init(ops: [OperationHistoryFixture.operation("b")], source: "log")])
            let store = EbbStore(); store.connection = .ready(client)
            await store.operationHistory.load(client: client, paged: true)
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "page")
            let task = Task { await store.operationHistory.load(client: client, paged: true, older: true) }
            await gate.waitUntilHeld(); await store.stop(); await gate.release(); await task.value
            #expect(store.operationHistory.phase == .idle && store.operations.map(\.id) == ["a"])
        }
    }
}
