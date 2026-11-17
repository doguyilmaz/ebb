import EbbCore
import EbbRuntime
import XCTest
@testable import EbbDesktop

@MainActor
final class ImageSearchPreviewOwnershipTests: XCTestCase {
    func testStopDrainsInFlightPreviewBeforeRetiringItsCatalog() async throws {
        let (store, client) = try await ImageSearchLayoutFixture.store()
        let owner = store.imageSearch
        let result = try XCTUnwrap(owner.phase.displayed)
        await client.holdCheck()
        let preview = Task { try await owner.loadPreview(result.comparison.reference, resultID: result.id) }
        await client.waitForCheck()
        let stopping = owner.cancel()
        let before = await client.cancelledIDs()
        XCTAssertTrue(before.isEmpty)
        XCTAssertTrue(owner.isBusy)
        await client.releaseCheck()
        do { _ = try await preview.value; XCTFail("Cancelled preview published") }
        catch { XCTAssertTrue(error is CancellationError, "Cancellation must win over a late transport error") }
        await stopping.value
        let after = await client.cancelledIDs()
        XCTAssertEqual(after, [result.id])
        XCTAssertFalse(owner.isBusy)
        await store.stop()
    }

    func testReplacementWaitsForOldPreviewAndRejectsItsLateFailure() async throws {
        let (store, client) = try await ImageSearchLayoutFixture.store()
        let owner = store.imageSearch
        let result = try XCTUnwrap(owner.phase.displayed)
        await client.holdCheck()
        let preview = Task { try await owner.loadPreview(result.comparison.reference, resultID: result.id) }
        await client.waitForCheck()
        let request = ImageCatalogRequest(id: String(repeating: "c", count: 32), path: result.summary.root)
        let replacement = owner.search(request, referencePath: result.comparison.reference.path, client: client)
        let before = await client.startedRequests()
        XCTAssertEqual(before.count, 1)
        await client.releaseCheck()
        do { _ = try await preview.value; XCTFail("Retired preview published") }
        catch { XCTAssertTrue(error is CancellationError) }
        await replacement.value
        XCTAssertEqual(owner.phase.displayed?.id, request.id)
        let retired = await client.cancelledIDs()
        XCTAssertEqual(retired, [result.id])
        await store.stop()
    }
}
