import EbbCore
import Foundation
import XCTest
@testable import EbbRuntime

final class ImageCatalogComparisonTests: XCTestCase {
    func testLargeCatalogUsesCountBatchesAndChecksEveryBatchWithoutTruncation() async throws {
        let client = ImageCatalogFixtureClient(count: 1100, skip: true), probe = ImageCatalogAnalysisProbe()
        let search = ImageCatalogComparison(analyze: { try await probe.analyze($0, $1, $2) })
        let result = try await search.compare(state: client.ready, request: client.request, referencePath: client.candidates[0].path, client: client, progress: { await probe.record($0) })
        XCTAssertEqual(result.comparison.ranked.count, 1099)
        XCTAssertEqual(result.catalogSkipped.map(\.reason), ["empty"])
        let batches = await probe.batches, offsets = await client.offsets, checks = await client.checks, progress = await probe.progress
        XCTAssertEqual(batches.map { $0.count - 1 }, [512, 512, 75])
        XCTAssertEqual(offsets, [0, 256, 512, 768, 1024])
        XCTAssertEqual(checks.count, 9)
        for batch in batches { XCTAssertEqual(batch.first?.path, client.candidates[0].path) }
        for index in 0..<3 {
            XCTAssertEqual(checks[index * 2], checks[index * 2 + 1])
            XCTAssertEqual(checks[index * 2], checks[6 + index])
        }
        XCTAssertEqual(progress.last, .validating(completed: 1100, total: 1100))
        let completed = progress.compactMap { if case .comparing(let done, let total) = $0 { XCTAssertEqual(total, 1100); return done }; return nil }
        XCTAssertEqual(completed, completed.sorted()); XCTAssertEqual(completed.last, 1100)
        XCTAssertEqual(result.comparison.ranked.map { $0.candidate.path }, Array(client.candidates.dropFirst().map(\.path)))
    }

    func testByteBudgetIncludesReferenceInEveryBatch() async throws {
        let client = ImageCatalogFixtureClient(count: 34, bytes: 32 << 20), probe = ImageCatalogAnalysisProbe()
        let search = ImageCatalogComparison(analyze: { try await probe.analyze($0, $1, $2) })
        let result = try await search.compare(state: client.ready, request: client.request, referencePath: client.candidates[0].path, client: client)
        let batches = await probe.batches
        XCTAssertEqual(batches.map { $0.count - 1 }, [15, 15, 3])
        XCTAssertTrue(batches.allSatisfy { $0.reduce(UInt64(0)) { $0 + $1.logicalBytes } <= 512 << 20 })
        XCTAssertEqual(result.comparison.ranked.count, 33)
    }

    func testEscapedLongPathsFitTheHelpersJSONBodyLimit() async throws {
        let folder = "/selected/" + (0..<10).map { "part-\($0)-" + String(repeating: "\u{1}", count: 80) }.joined(separator: "/")
        let client = ImageCatalogFixtureClient(count: 330, folder: folder), probe = ImageCatalogAnalysisProbe()
        let search = ImageCatalogComparison(analyze: { try await probe.analyze($0, $1, $2) })
        let result = try await search.compare(state: client.ready, request: client.request, referencePath: client.candidates[0].path, client: client)
        XCTAssertEqual(result.comparison.ranked.count, 329)
        let checks = await client.checks, batches = await probe.batches
        XCTAssertGreaterThan(batches.count, 1, "Path escaping must participate in batch admission")
        for paths in checks { XCTAssertLessThanOrEqual(try JSONEncoder().encode(ImageCatalogCheckRequest(paths: paths)).count, 1 << 20) }
    }

    func testIncompleteForeignRepeatedAndChangedObservationsNeverEnterAnalysis() async throws {
        for fault in ImageCatalogFixtureClient.Fault.allCases where fault != .none {
            let client = ImageCatalogFixtureClient(), probe = ImageCatalogAnalysisProbe()
            await client.setFault(fault)
            let search = ImageCatalogComparison(analyze: { try await probe.analyze($0, $1, $2) })
            do { _ = try await search.compare(state: client.ready, request: client.request, referencePath: client.candidates[0].path, client: client); XCTFail("Accepted \(fault)") }
            catch { XCTAssertTrue(error is ImageCatalogComparisonError) }
            let batches = await probe.batches
            XCTAssertTrue(batches.isEmpty, "Unverified metadata entered content work: \(fault)")
        }
    }

    func testChangedPostAnalysisCheckDiscardsResult() async throws {
        let client = ImageCatalogFixtureClient(), probe = ImageCatalogAnalysisProbe()
        await client.setFault(.checkChanged, atCheck: 2)
        let search = ImageCatalogComparison(analyze: { try await probe.analyze($0, $1, $2) })
        do { _ = try await search.compare(state: client.ready, request: client.request, referencePath: client.candidates[0].path, client: client); XCTFail("Published changed content") }
        catch { XCTAssertEqual(error as? ImageCatalogComparisonError, .changed) }
        let batches = await probe.batches
        XCTAssertEqual(batches.count, 1)
    }

    func testCancellationAtPostCheckCannotPublishAndOwnerCanBeReused() async throws {
        let client = ImageCatalogFixtureClient(), probe = ImageCatalogAnalysisProbe(), held = expectation(description: "post-check held")
        await client.holdCheck(2) { held.fulfill() }
        let search = ImageCatalogComparison(analyze: { try await probe.analyze($0, $1, $2) })
        let task = Task { try await search.compare(state: client.ready, request: client.request, referencePath: client.candidates[0].path, client: client) }
        await fulfillment(of: [held], timeout: 3)
        do { _ = try await search.compare(state: client.ready, request: client.request, referencePath: client.candidates[0].path, client: client); XCTFail("Concurrent owner admitted") }
        catch { XCTAssertEqual(error as? ImageCatalogComparisonError, .busy) }
        await client.failChecks(true)
        task.cancel(); await client.release()
        do { _ = try await task.value; XCTFail("Late result published") } catch { XCTAssertTrue(error is CancellationError) }
        await client.failChecks(false)
        let result = try await search.compare(state: client.ready, request: client.request, referencePath: client.candidates[0].path, client: client)
        XCTAssertEqual(result.comparison.ranked.count, 2)
    }

    func testEarlierBatchMutationDuringLaterAnalysisPreventsFinalPublication() async throws {
        let client = ImageCatalogFixtureClient(count: 514), probe = ImageCatalogAnalysisProbe()
        let search = ImageCatalogComparison(analyze: { reference, candidates, progress in
            let report = try await probe.analyze(reference, candidates, progress)
            if candidates.count == 1 { await client.change(client.candidates[1].path) }
            return report
        })
        do { _ = try await search.compare(state: client.ready, request: client.request, referencePath: client.candidates[0].path, client: client); XCTFail("Earlier batch changed during later work but result was published") }
        catch { XCTAssertEqual(error as? ImageCatalogComparisonError, .changed) }
    }

    func testExpiredCatalogAndAbsentReferenceNeverReadContent() async throws {
        let expired = ImageCatalogFixtureClient(expires: Date().addingTimeInterval(-1)), empty = ImageCatalogFixtureClient(count: 0), probe = ImageCatalogAnalysisProbe()
        let search = ImageCatalogComparison(analyze: { try await probe.analyze($0, $1, $2) })
        do { _ = try await search.compare(state: expired.ready, request: expired.request, referencePath: "/selected/00000.png", client: expired); XCTFail("Expired catalog admitted") }
        catch { XCTAssertEqual(error as? ImageCatalogComparisonError, .expired) }
        do { _ = try await search.compare(state: empty.ready, request: empty.request, referencePath: "/selected/00000.png", client: empty); XCTFail("Unknown reference admitted") }
        catch { XCTAssertEqual(error as? ImageCatalogComparisonError, .referenceUnavailable) }
        let batches = await probe.batches, offsets = await expired.offsets
        XCTAssertTrue(batches.isEmpty); XCTAssertTrue(offsets.isEmpty)
    }
}
