import EbbCore
import EbbRuntime
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class ImageSearchTests: XCTestCase {
    private func request(_ path: String = "/selected") -> ImageCatalogRequest {
        .init(id: UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased(), path: path)
    }
    private func search(_ probe: ImageSearchComparisonProbe) -> ImageSearch {
        ImageSearch(compare: { try await probe.compare($0, $1, $2, $3, $4) })
    }
    func testReplacementWaitsForLateStartAndRetiresOnlyItsOriginalOwner() async {
        let client = ImageSearchFixtureClient(), probe = ImageSearchComparisonProbe(), state = search(probe)
        await client.holdStart()
        let original = request(), replacement = request("/second")
        let first = state.search(original, referencePath: original.path + "/ref.png", client: client)
        await client.waitForStarts(1)
        let second = state.search(replacement, referencePath: replacement.path + "/ref.png", client: client)
        await client.waitForCancellations(1)
        let before = await client.startedRequests()
        XCTAssertEqual(before.map(\.id), [original.id]); XCTAssertNil(state.phase.displayed)
        await client.releaseStart(); await first.value; await second.value
        XCTAssertEqual(state.phase.displayed?.id, replacement.id)
        let cancelled = await client.cancelledIDs()
        XCTAssertEqual(cancelled, [original.id])
        await state.stop()
    }
    func testLateNativeAnalysisCannotPublishProgressOrResultIntoNewSource() async {
        let old = ImageSearchFixtureClient(), next = ImageSearchFixtureClient(), probe = ImageSearchComparisonProbe(), state = search(probe)
        await probe.holdNext()
        let first = state.search(request(), referencePath: "/selected/ref.png", client: old)
        await probe.waitForComparison()
        let replacement = request()
        let second = state.search(replacement, referencePath: "/selected/ref.png", client: next)
        XCTAssertNil(state.phase.displayed)
        await old.waitForCancellations(1)
        let pendingStarts = await next.startedRequests()
        XCTAssertTrue(pendingStarts.isEmpty, "New source must wait for old native content work to drain")
        await probe.release(); await first.value; await second.value
        XCTAssertEqual(state.phase.displayed?.id, replacement.id)
        let oldStarts = await old.startedRequests(), newStarts = await next.startedRequests()
        XCTAssertEqual(oldStarts.count, 1); XCTAssertEqual(newStarts.map(\.id), [replacement.id])
        await state.stop()
    }
    func testEarlierResultSurvivesDifferentOptionsFailureStopAndRetryForSameClient() async {
        let client = ImageSearchFixtureClient(), probe = ImageSearchComparisonProbe(), state = search(probe)
        let original = request()
        await state.search(original, referencePath: "/selected/ref.png", client: client).value
        await probe.failNext()
        let changedOptions = request("/other")
        await state.search(changedOptions, referencePath: "/other/second.png", client: client).value
        guard case .failed = state.phase else { return XCTFail("Changed check was not surfaced") }
        XCTAssertEqual(state.phase.displayed?.id, original.id)
        await probe.holdNext()
        let changed = state.search(request("/other"), referencePath: "/other/second.png", client: client)
        XCTAssertEqual(state.phase.displayed?.id, original.id)
        XCTAssertFalse(state.canLoadPreviews(for: original.id))
        await probe.waitForComparison()
        let stop = state.cancel()
        await probe.release(); await changed.value; await stop.value
        XCTAssertEqual(state.phase.displayed?.id, original.id)
        let retry = state.search(request("/other"), referencePath: "/other/second.png", client: client)
        XCTAssertEqual(state.phase.displayed?.id, original.id)
        await retry.value
        XCTAssertEqual(state.phase.displayed?.comparison.reference.path, "/other/second.png")
        let replacement = state.search(request("/other"), referencePath: "/other/second.png", client: ImageSearchFixtureClient())
        XCTAssertNil(state.phase.displayed)
        await replacement.value
        await state.stop()
    }
    func testRepeatedReplacementCannotLoseFailedRetirement() async {
        let client = ImageSearchFixtureClient(), probe = ImageSearchComparisonProbe(), state = search(probe)
        let original = request()
        await state.search(original, referencePath: "/selected/ref.png", client: client).value
        await client.holdCancellation(refusing: true)
        let second = state.search(request(), referencePath: "/selected/ref.png", client: client)
        await client.waitForCancellations(1)
        let third = state.search(request(), referencePath: "/selected/ref.png", client: client)
        await client.releaseCancellation(); await second.value; await third.value
        let requests = await client.startedRequests()
        XCTAssertEqual(requests.map(\.id), [original.id])
        guard case .failed = state.phase else { return XCTFail("Failed retirement hidden") }
        await client.allowCancellation()
        let retry = request()
        await state.search(retry, referencePath: "/selected/ref.png", client: client).value
        XCTAssertEqual(state.phase.displayed?.id, retry.id)
        await state.stop()
    }
    func testCancellationDrainsNativeWorkAndPreservesPreviousComparison() async {
        let client = ImageSearchFixtureClient(), probe = ImageSearchComparisonProbe(), state = search(probe)
        let original = request()
        await state.search(original, referencePath: "/selected/ref.png", client: client).value
        await probe.holdNext()
        let task = state.search(request(), referencePath: "/selected/ref.png", client: client)
        await probe.waitForComparison()
        let stop = state.cancel()
        await client.waitForCancellations(2)
        XCTAssertTrue(state.isBusy)
        XCTAssertEqual(state.phase.displayed?.id, original.id)
        await probe.release(); await task.value; await stop.value
        guard case .stopped = state.phase else { return XCTFail("Late native result replaced cancellation") }
        XCTAssertEqual(state.phase.displayed?.id, original.id)
        XCTAssertFalse(state.isBusy)
        await state.stop()
    }
    func testControllerReleaseDoesNotLeakWhileStartIsHeld() async {
        let client = ImageSearchFixtureClient(), probe = ImageSearchComparisonProbe()
        await client.holdStart()
        var state: ImageSearch? = search(probe)
        weak let weakState = state
        let task = state?.search(request(), referencePath: "/selected/ref.png", client: client)
        await client.waitForStarts(1)
        state = nil
        XCTAssertNil(weakState)
        await client.releaseStart(); await task?.value
        let cancelled = await client.cancelledIDs()
        XCTAssertEqual(cancelled.count, 1)
    }
    func testCancelledBeforeStartMakesNoServerRequest() async {
        let client = ImageSearchFixtureClient(), probe = ImageSearchComparisonProbe(), state = search(probe)
        let task = state.search(request(), referencePath: "/selected/ref.png", client: client)
        let stop = state.cancel(clear: true)
        await task.value; await stop.value
        let starts = await client.startedRequests(), cancellations = await client.cancelledIDs()
        XCTAssertTrue(starts.isEmpty); XCTAssertTrue(cancellations.isEmpty)
        guard case .idle = state.phase else { return XCTFail("Clear should restore idle") }
    }

    func testEjectStopsHeldComparisonAndIgnoresItsLateResult() async throws {
        let client = ImageSearchFixtureClient(), probe = ImageSearchComparisonProbe(), owner = search(probe)
        addTeardownBlock { await probe.release(); await owner.stop() }
        let original = request("/Volumes/Photos/Folder")
        await owner.search(original, referencePath: original.path + "/ref.png", client: client).value
        await probe.holdNext()
        let next = request(original.path)
        let analysis = owner.search(next, referencePath: next.path + "/other.png", client: client)
        await probe.waitForComparison()
        let retirement = try XCTUnwrap(owner.volumeUnmounted(at: "/Volumes/Photos"))
        XCTAssertEqual(owner.phase.displayed?.id, original.id)
        XCTAssertFalse(owner.canRevealResult(original.id))
        await probe.release()
        await analysis.value; await retirement.value
        guard case .disconnected(let display, let folder) = owner.phase else { return XCTFail("Expected disconnected comparison") }
        XCTAssertEqual(display?.id, original.id)
        XCTAssertEqual(folder, original.path)
        let cancelled = await client.cancelledIDs()
        XCTAssertEqual(Set(cancelled), [original.id, next.id])
    }

    func testEjectOfEarlierResultDoesNotStopSearchOnAnotherVolume() async {
        let client = ImageSearchFixtureClient(), probe = ImageSearchComparisonProbe(), owner = search(probe)
        addTeardownBlock { await probe.release(); await owner.stop() }
        let earlier = request("/Volumes/Media/Archive")
        await owner.search(earlier, referencePath: earlier.path + "/ref.png", client: client).value
        await probe.holdNext()
        let current = request("/Volumes/Media backup/Archive")
        let analysis = owner.search(current, referencePath: current.path + "/ref.png", client: client)
        await probe.waitForComparison()
        XCTAssertNil(owner.volumeUnmounted(at: "/Volumes/Media"))
        XCTAssertTrue(owner.isBusy)
        XCTAssertEqual(owner.phase.displayed?.id, earlier.id)
        XCTAssertFalse(owner.canRevealResult(earlier.id))
        await probe.release(); await analysis.value
        XCTAssertTrue(owner.canRevealResult(current.id))
        XCTAssertTrue(owner.canLoadPreviews(for: current.id))
        XCTAssertFalse(owner.canRevealResult(earlier.id))
    }
}
