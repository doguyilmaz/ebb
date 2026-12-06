import EbbCore
import EbbRuntime
import XCTest
@testable import EbbDesktop

@MainActor
final class ImageSearchPreviewOwnershipTests: XCTestCase {
    func testPhotoWipeRequiresTheRecordedReferenceAndCandidate() async throws {
        let (store, client) = try await ImageSearchLayoutFixture.store(count: 2)
        let owner = store.imageSearch
        addTeardownBlock { await store.stop() }
        let result = try XCTUnwrap(owner.phase.displayed)
        let reference = result.comparison.reference
        let candidate = try XCTUnwrap(result.comparison.ranked.first?.candidate)
        let unstamped = DuplicatePreviewRequest(path: candidate.path, logicalBytes: candidate.logicalBytes,
            modified: candidate.modified, resultTime: candidate.resultTime)
        for (left, right) in [(candidate, reference), (reference, reference),
                              (reference, candidate.selectingPage(2)), (reference, unstamped)] {
            do {
                _ = try await owner.loadPhotoPair(.init(resultID: result.id, reference: left, candidate: right))
                XCTFail("Unverified photo pair reached the catalog")
            } catch { XCTAssertEqual(error as? DuplicatePreviewError, .unverified) }
        }
        do {
            _ = try await owner.loadPhotoPair(.init(resultID: result.id, reference: reference, candidate: candidate))
            XCTFail("Fixture should refuse its catalog check")
        } catch { XCTAssertEqual(error as? EbbClientError, .invalidResponse) }
        let checked = await client.checkedPaths()
        XCTAssertEqual(checked, [[reference.path, candidate.path]])
    }

    func testPairedPDFReadChecksBothRecordedPathsAndRejectsCrossPageRequests() async throws {
        let request = ImageCatalogRequest(id: "paired", path: ImageSearchLayoutFixture.folder, kind: .pdf)
        let client = ImageSearchFixtureClient()
        let owner = ImageSearch(compare: { _, request, _, _, _ in await ImageSearchLayoutFixture.result(request, count: 2) })
        let initial = ImageSearchLayoutFixture.result(request, count: 2)
        await owner.search(request, referencePath: initial.comparison.reference.path, client: client).value
        let reference = initial.comparison.reference.selectingPage(2)
        let candidate = try XCTUnwrap(initial.comparison.ranked.first?.candidate).selectingPage(2)
        for invalid in [
            PDFComparisonPreviewRequest(resultID: request.id, reference: reference, candidate: candidate.selectingPage(3)),
            PDFComparisonPreviewRequest(resultID: request.id, reference: candidate, candidate: reference),
            PDFComparisonPreviewRequest(resultID: request.id, reference: reference, candidate: reference),
        ] {
            do { _ = try await owner.loadPDFPages(invalid); XCTFail("Invalid pair reached the catalog") }
            catch { XCTAssertEqual(error as? DuplicatePreviewError, .unverified) }
        }
        let pair = PDFComparisonPreviewRequest(resultID: request.id, reference: reference, candidate: candidate)
        do { _ = try await owner.loadPDFPages(pair); XCTFail("Fixture should refuse its catalog check") }
        catch { XCTAssertEqual(error as? EbbClientError, .invalidResponse) }
        let paths = await client.checkedPaths()
        XCTAssertEqual(paths, [[reference.path, candidate.path]])
        await owner.stop()
    }

    func testPreviewMembershipAgreesWithExactRequestEqualityAtTheCatalogLimit() throws {
        let request = ImageCatalogRequest(id: String(repeating: "a", count: 32), path: ImageSearchLayoutFixture.folder)
        let result = ImageSearchLayoutFixture.result(request, count: 19_998)
        let last = try XCTUnwrap(result.comparison.ranked.last?.candidate)
        let changed = [
            DuplicatePreviewRequest(path: last.path, logicalBytes: last.logicalBytes + 1, modified: last.modified, resultTime: last.resultTime, stamp: last.stamp),
            DuplicatePreviewRequest(path: last.path, logicalBytes: last.logicalBytes, modified: last.modified + 1, resultTime: last.resultTime, stamp: last.stamp),
            DuplicatePreviewRequest(path: last.path, logicalBytes: last.logicalBytes, modified: last.modified, resultTime: "retired", stamp: last.stamp),
            DuplicatePreviewRequest(path: last.path, logicalBytes: last.logicalBytes, modified: last.modified, resultTime: last.resultTime),
            DuplicatePreviewRequest(path: result.summary.root + "/empty.png", logicalBytes: last.logicalBytes, modified: last.modified, resultTime: last.resultTime)
        ]
        let accepted = [result.comparison.reference, last, last.selectingPage(2).selectingResolution(.inspection)]
        for item in accepted { XCTAssertTrue(result.containsPreviewSource(item)) }
        for item in changed { XCTAssertFalse(result.containsPreviewSource(item)) }

        guard ProcessInfo.processInfo.environment["EBB_MEASURE_PREVIEW_LOOKUP"] == "1" else { return }
        let queries = Array(accepted.dropFirst()) + changed
        func linear(_ item: DuplicatePreviewRequest) -> Bool {
            let source = item.selectingPage(1).selectingResolution(.thumbnail)
            return result.comparison.reference == source || result.comparison.ranked.contains { $0.candidate == source }
        }
        func measure(_ lookup: (DuplicatePreviewRequest) -> Bool) -> (count: Int, nanoseconds: UInt64) {
            let start = DispatchTime.now().uptimeNanoseconds
            var found = 0
            for _ in 0..<20 { for query in queries where lookup(query) { found += 1 } }
            return (found, DispatchTime.now().uptimeNanoseconds - start)
        }
        for _ in 0..<5 {
            let old = measure(linear), new = measure(result.containsPreviewSource)
            XCTAssertEqual(old.count, new.count)
            print("PREVIEW_LOOKUP candidates=\(result.comparison.ranked.count) requests=\(queries.count * 20) linear_ns=\(old.nanoseconds) indexed_ns=\(new.nanoseconds)")
        }
    }

    func testOnlyTheExactRankedRequestReachesTheCatalog() async throws {
        let (store, client) = try await ImageSearchLayoutFixture.store()
        let owner = store.imageSearch
        let result = try XCTUnwrap(owner.phase.displayed)
        let candidate = try XCTUnwrap(result.comparison.ranked.last?.candidate)
        let wrongStamp = DuplicatePreviewRequest(path: candidate.path, logicalBytes: candidate.logicalBytes,
            modified: candidate.modified, resultTime: candidate.resultTime)
        do { _ = try await owner.loadPreview(wrongStamp, resultID: result.id); XCTFail("Request without its recorded stamp was admitted") }
        catch { XCTAssertEqual(error as? DuplicatePreviewError, .unverified) }
        do { _ = try await owner.loadPreview(candidate.selectingPage(2), resultID: result.id); XCTFail("A second image page was admitted") }
        catch { XCTAssertEqual(error as? DuplicatePreviewError, .unverified) }
        let rejected = await client.checkCount()
        XCTAssertEqual(rejected, 0)
        do { _ = try await owner.loadPreview(candidate.selectingResolution(.inspection), resultID: result.id); XCTFail("Fixture should refuse its catalog check") }
        catch { XCTAssertEqual(error as? EbbClientError, .invalidResponse) }
        let accepted = await client.checkCount()
        XCTAssertEqual(accepted, 1)
        await store.stop()
    }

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
