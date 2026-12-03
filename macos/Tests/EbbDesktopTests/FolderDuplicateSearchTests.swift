import Combine
import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class FolderDuplicateSearchTests: XCTestCase {
    func testLateStartCannotPublishAfterCancellationAndReplacementWaitsForIt() async throws {
        let client = FolderDuplicateFixtureClient(), state = FolderDuplicateSearch()
        await client.holdStart()
        let original = FolderDuplicatesRequest(path: "/selected")
        let first = state.search(original, client: client)
        await client.waitForStarts(1)
        let replacement = FolderDuplicatesRequest(path: "/second")
        let second = state.search(replacement, client: client)
        await client.waitForCancellations(1)
        let before = await client.startedRequests()
        XCTAssertEqual(before.map(\.id), [original.id])
        XCTAssertNil(state.phase.ready)
        await client.releaseStart(); await first.value; await second.value
        XCTAssertEqual(state.phase.ready?.id, replacement.id)
        let cancelled = await client.cancelledIDs()
        XCTAssertEqual(cancelled, [original.id], "Retiring one job uses one DELETE, including its late response")
        await state.stop()
    }

    func testRepeatedReplacementCannotLoseAnUnacknowledgedCancellation() async throws {
        let client = FolderDuplicateFixtureClient(), state = FolderDuplicateSearch()
        let original = FolderDuplicatesRequest(path: "/selected")
        await state.search(original, client: client).value
        await client.holdCancellation(refusing: true)
        let second = state.search(.init(path: original.path), client: client)
        await client.waitForCancellations(1)
        let third = state.search(.init(path: original.path), client: client)
        await client.releaseCancellation(); await second.value; await third.value
        let requests = await client.startedRequests()
        XCTAssertEqual(requests.map(\.id), [original.id], "A queued replacement must not drop the old job's failed retirement")
        XCTAssertNil(state.phase.ready)
        guard case .failed = state.phase else { return XCTFail("An unconfirmed cancellation must remain visible") }
        await client.allowCancellation()
        let retry = FolderDuplicatesRequest(path: original.path)
        await state.search(retry, client: client).value
        XCTAssertEqual(state.phase.ready?.id, retry.id)
        await state.stop()
    }

    func testRecheckRetainsComparisonButImmediatelyRevokesRemovalAuthority() async throws {
        let client = FolderDuplicateFixtureClient(), state = FolderDuplicateSearch()
        let request = FolderDuplicatesRequest(path: "/selected")
        await state.search(request, client: client).value
        let original = try XCTUnwrap(state.phase.ready)
        await client.holdStart()
        let task = state.search(.init(path: request.path), client: client)
        XCTAssertEqual(state.phase.displayed?.id, original.id)
        XCTAssertFalse(state.owns(id: original.id, resultTime: original.result.time))
        await client.waitForStarts(2)
        let cancel = state.cancel()
        await client.waitForCancellations(2)
        await client.releaseStart(); await task.value; await cancel.value
        XCTAssertEqual(state.phase.displayed?.id, original.id)
        XCTAssertNil(state.phase.ready)
        XCTAssertFalse(state.isBusy)
        await state.stop()
    }

    func testNewClientDoesNotInheritOldFailureOrLateReadyResult() async throws {
        let old = FolderDuplicateFixtureClient(), next = FolderDuplicateFixtureClient(), state = FolderDuplicateSearch()
        await old.holdStart()
        let original = state.search(.init(path: "/old"), client: old)
        await old.waitForStarts(1)
        let replacement = FolderDuplicatesRequest(path: "/new")
        let current = state.search(replacement, client: next)
        XCTAssertNil(state.phase.displayed)
        await old.waitForCancellations(1); await old.releaseStart()
        await original.value; await current.value
        XCTAssertEqual(state.phase.ready?.id, replacement.id)
        await state.stop()
    }

    func testRetiringOldReviewDoesNotReplaceNewSearchProgress() async throws {
        let client = FolderDuplicateFixtureClient(), state = FolderDuplicateSearch()
        let original = FolderDuplicatesRequest(path: "/selected")
        await state.search(original, client: client).value
        await client.holdStart()
        let request = FolderDuplicatesRequest(path: original.path)
        let replacement = state.search(request, client: client)
        await client.waitForStarts(2)
        state.invalidate(id: original.id)
        XCTAssertTrue(state.isBusy, "An old review must not turn the running search into an expired result")
        XCTAssertNil(state.phase.ready)
        await client.releaseStart(); await replacement.value
        XCTAssertEqual(state.phase.ready?.id, request.id)
        await state.stop()
    }

    func testUnstartedCancellationDoesNotCreateAServerJob() async {
        let client = FolderDuplicateFixtureClient(), state = FolderDuplicateSearch()
        let task = state.search(.init(path: "/never-started"), client: client)
        let stop = state.cancel(clear: true)
        await task.value; await stop.value
        let requests = await client.startedRequests(), cancellations = await client.cancelledIDs()
        XCTAssertTrue(requests.isEmpty); XCTAssertTrue(cancellations.isEmpty)
        guard case .idle = state.phase else { return XCTFail("Cleared search should be idle") }
    }

    func testOwnedTaskDoesNotRetainControllerAndLateResponseReleasesJob() async {
        let client = FolderDuplicateFixtureClient()
        await client.holdStart()
        var state: FolderDuplicateSearch? = FolderDuplicateSearch()
        weak let weakState = state
        let task = state?.search(.init(path: "/selected"), client: client)
        await client.waitForStarts(1)
        state = nil
        XCTAssertNil(weakState)
        await client.releaseStart(); await task?.value
        let cancelled = await client.cancelledIDs()
        XCTAssertEqual(cancelled.count, 1)
    }

    func testCompletedSearchMustBelongToTheExactChosenFolderAndReference() {
        let first = "/selected/caf\u{e9}", second = "/selected/cafe\u{301}"
        XCTAssertFalse(DuplicateSearchSource.folder(first).contains(second))
        XCTAssertNotEqual(DuplicateSearchSource.folder(first), .folder(second))
        XCTAssertFalse(DuplicateSearchScope.contains(second + "/copy", in: first))
        XCTAssertNotEqual(DuplicateSearchSelection(path: "/selected", minimum: 1, reference: first),
                          DuplicateSearchSelection(path: "/selected", minimum: 1, reference: second))
        let byFolder = FolderDuplicatesRequest(path: first)
        let byFile = FolderDuplicatesRequest(path: "/selected", referencePath: first + ".pdf")
        for (request, changed) in [
            (byFolder, FolderDuplicatesRequest(id: byFolder.id, path: second)),
            (byFile, FolderDuplicatesRequest(id: byFile.id, path: "/selected", referencePath: second + ".pdf"))
        ] {
            let snapshot = FolderDuplicateFixtureClient.ready(request)
            XCTAssertNotNil(FolderDuplicateReady(snapshot, request: request))
            XCTAssertNil(FolderDuplicateReady(snapshot, request: changed))
        }
    }

    func testReadyValidationAndPrivateProofCannotFallBackToLegacyRemoval() throws {
        let request = FolderDuplicatesRequest(path: "/selected")
        let snapshot = FolderDuplicateFixtureClient.ready(request)
        let ready = try XCTUnwrap(FolderDuplicateReady(snapshot, request: request))
        XCTAssertNil(FolderDuplicateReady(snapshot, request: .init(path: request.path)))
        XCTAssertNil(FolderDuplicateReady(snapshot, request: .init(id: request.id, path: "/other")))
        XCTAssertNil(FolderDuplicateReady(snapshot, request: .init(id: request.id, path: request.path, minSize: 100_000_000)))
        XCTAssertNil(FolderDuplicateReady(FolderDuplicateFixtureClient.ready(request, verification: "stable-files-v1"), request: request))
        XCTAssertNil(FolderDuplicateReady(snapshot, request: request, now: ready.expires))
        let legacy = DuplicateReviewReadiness(checking: false, supported: true, result: ready.result, staleResultTime: nil)
        XCTAssertFalse(legacy.canReview)
        let expired = DuplicateReviewReadiness(checking: false, supported: true, result: ready.result, staleResultTime: nil, independentOwnerAvailable: false)
        XCTAssertFalse(expired.canReview)
        let owned = DuplicateReviewReadiness(checking: false, supported: true, result: ready.result, staleResultTime: nil, independentOwnerAvailable: true)
        XCTAssertTrue(owned.canReview)
    }
}
