import Combine
import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class ImageSearchStoreTests: XCTestCase {
    private func makeStore(_ probe: ImageSearchComparisonProbe) async throws -> EbbStore {
        await DesktopTransport.shared.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47340/api/v1")), token: "image-store-fixture", session: URLSession(configuration: configuration))
        let state = ImageSearch(compare: { try await probe.compare($0, $1, $2, $3, $4) })
        let store = EbbStore(imageSearch: state)
        store.connection = .ready(client); store.section = .duplicates
        store.engineCapabilities = ["image-candidate-catalog-v1"]
        return store
    }
    func testCapabilityAndReferenceAdmissionNeverFallBackToExactSearch() async throws {
        let store = try await makeStore(ImageSearchComparisonProbe())
        store.engineCapabilities = []
        store.findSimilarImages(in: "/selected", referencePath: "/selected/ref.png")
        XCTAssertNotNil(store.error)
        store.engineCapabilities = ["image-candidate-catalog-v1"]; store.error = nil
        store.findSimilarImages(in: "/selected", referencePath: "/elsewhere/ref.png")
        XCTAssertNotNil(store.error)
        let visual = await DesktopTransport.shared.count("images"), exact = await DesktopTransport.shared.count("duplicates")
        XCTAssertEqual(visual, 0); XCTAssertEqual(exact, 0)
        XCTAssertFalse(store.imageSearch.isBusy)
        await store.stop()
    }
    func testIndependentSearchPreservesScanAndNormalizesOnlyKnownPathAlias() async throws {
        let probe = ImageSearchComparisonProbe(), store = try await makeStore(probe), ready = expectation(description: "visual ready")
        let observer = store.imageSearch.$phase.sink { if case .ready = $0 { ready.fulfill() } }
        store.findSimilarImages(in: "/tmp/selected", referencePath: "/private/tmp/selected/ref.png")
        await fulfillment(of: [ready], timeout: 3); observer.cancel()
        XCTAssertNil(store.status?.last)
        XCTAssertEqual(store.imageSearch.phase.displayed?.comparison.reference.path, "/tmp/selected/ref.png")
        let scans = await DesktopTransport.shared.count("scans"), exact = await DesktopTransport.shared.count("duplicates")
        XCTAssertEqual(scans, 0); XCTAssertEqual(exact, 0)
        await store.stop()
        XCTAssertNil(store.imageSearch.phase.displayed)
        let cancellations = await DesktopTransport.shared.count("image-cancel")
        XCTAssertEqual(cancellations, 1)
    }
    func testStopDrainsNativeComparisonWithoutStoppingExactOwner() async throws {
        let probe = ImageSearchComparisonProbe(), store = try await makeStore(probe)
        await probe.holdNext()
        store.findSimilarImages(in: "/selected", referencePath: "/selected/ref.png")
        await probe.waitForComparison()
        XCTAssertTrue(store.working); XCTAssertTrue(store.duplicateRunning)
        await store.findDuplicates(minSize: 1_000_000)
        let stopping = expectation(description: "native stop began")
        let observer = store.imageSearch.$phase.sink { if case .cancelling = $0 { stopping.fulfill() } }
        let task = Task { await store.stopDuplicates() }
        await fulfillment(of: [stopping], timeout: 3); observer.cancel()
        XCTAssertTrue(store.working)
        await probe.release(); await task.value
        guard case .stopped = store.imageSearch.phase else { return XCTFail("Stop did not settle") }
        XCTAssertFalse(store.working)
        let exact = await DesktopTransport.shared.count("duplicates"), exactStop = await DesktopTransport.shared.count("current")
        XCTAssertEqual(exact, 0); XCTAssertEqual(exactStop, 0)
        await store.stop()
    }
    func testConnectionLossClearsDisplayAndCancelsOriginalClient() async throws {
        let probe = ImageSearchComparisonProbe(), store = try await makeStore(probe)
        await probe.holdNext()
        store.findSimilarImages(in: "/selected", referencePath: "/selected/ref.png")
        await probe.waitForComparison()
        store.connection = .failed("Fixture connection replaced")
        XCTAssertNil(store.imageSearch.phase.displayed)
        await probe.release(); await store.stop()
        XCTAssertNil(store.imageSearch.phase.displayed)
        let cancellations = await DesktopTransport.shared.count("image-cancel")
        XCTAssertEqual(cancellations, 1)
    }
}
