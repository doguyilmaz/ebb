import Combine
import EbbCore
import EbbRuntime
import XCTest
@testable import EbbDesktop

@MainActor
final class AppLibraryFreshnessTests: XCTestCase {
    func testManualReadSerializesWithFolderChangesAndRepeatedClicks() async throws {
        let fixture = AppLibraryFeedFixture(), gate = ReviewResponseGate(endpoint: "manual")
        let state = AppLibraryFreshnessState(open: { _ in fixture.feed })
        let watching = expectation(description: "File observation opened")
        let observation = state.$phase.sink { if $0 == .watching { watching.fulfill() } }
        var active = 0, reads = 0
        let pending = expectation(description: "One queued automatic read after the manual read")
        let watch = Task { await state.observe(paths: ["/owned"]) {
            XCTAssertEqual(active, 0)
            reads += 1; pending.fulfill()
            return .updated
        } }
        await fulfillment(of: [watching], timeout: 2); observation.cancel()
        let manual = Task { await state.refreshManually {
            active += 1
            await gate.pause("manual")
            active -= 1
            return .updated
        } }
        await gate.waitUntilHeld()
        fixture.continuation.yield(.changed)
        await state.refreshManually { XCTFail("Repeated activation started a competing read"); return .updated }
        XCTAssertEqual(reads, 0)
        await gate.release(); await manual.value
        await fulfillment(of: [pending], timeout: 2)
        watch.cancel(); await watch.value
        XCTAssertEqual(reads, 1)
    }

    func testBurstDuringHeldReadRetainsOnePendingRefreshAndDrainsOnCancellation() async throws {
        let fixture = AppLibraryFeedFixture(), gate = ReviewResponseGate(endpoint: "refresh")
        let state = AppLibraryFreshnessState(open: { _ in fixture.feed })
        var reads = 0
        let twice = expectation(description: "One refresh and one retained invalidation")
        let task = Task { await state.observe(paths: ["/owned"]) {
            reads += 1
            if reads == 1 { await gate.pause("refresh") }
            if reads == 2 { twice.fulfill() }
            return .updated
        } }
        fixture.continuation.yield(.initial); await gate.waitUntilHeld()
        for _ in 0..<10_000 { fixture.continuation.yield(.changed) }
        await gate.release(); await fulfillment(of: [twice], timeout: 2)
        task.cancel(); await task.value
        XCTAssertEqual(reads, 2); XCTAssertEqual(state.phase, .off)
        let stopped = await fixture.drain.stopped; XCTAssertTrue(stopped)
    }
    func testBusyDeferralResumesFromReadinessAndCancellationDoesNotWaitForAnotherEvent() async throws {
        let fixture = AppLibraryFeedFixture(), state = AppLibraryFreshnessState(open: { _ in fixture.feed })
        let deferred = expectation(description: "A mid-request interlock defers the update"), resumed = expectation(description: "Readiness resumes the retained update")
        var reads = 0
        let task = Task { await state.observe(paths: ["/owned"]) {
            reads += 1
            if reads == 1 { deferred.fulfill(); return .deferred }
            resumed.fulfill(); return .updated
        } }
        fixture.continuation.yield(.changed); await fulfillment(of: [deferred], timeout: 2)
        XCTAssertEqual(reads, 1)
        // Readiness may already be true when a short operation settles before
        // the next UI update. A fresh same-value readiness signal still resumes.
        state.setEligible(true); await fulfillment(of: [resumed], timeout: 2)
        state.setEligible(false); fixture.continuation.yield(.changed)
        task.cancel(); await task.value
        XCTAssertEqual(reads, 2); XCTAssertEqual(state.phase, .off)
    }
    func testIncompleteReadKeepsItsWarningUntilASuccessfulRead() async throws {
        let fixture = AppLibraryFeedFixture(omittedPaths: ["/owned/missing"]), state = AppLibraryFreshnessState(open: { _ in fixture.feed })
        let warned = expectation(description: "Incomplete reads need manual attention")
        let observation = state.$phase.sink { if $0.needsAttention { warned.fulfill() } }
        let issue = ApplicationCatalogueIssue(path: "/owned/unavailable", message: "Owned location is unavailable")
        let task = Task { await state.observe(paths: ["/owned"]) { .incomplete([issue]) } }
        fixture.continuation.yield(.changed); await fulfillment(of: [warned], timeout: 2)
        XCTAssertEqual(state.issues, [issue]); XCTAssertEqual(state.omittedPaths, ["/owned/missing"])
        state.didReadCatalogue(); XCTAssertEqual(state.phase, .watching); XCTAssertTrue(state.issues.isEmpty)
        observation.cancel(); task.cancel(); await task.value
    }
    func testUnchangedLiveMetadataRetainsTheNativeListingAndReportsTheCompletedRead() throws {
        let suite = "ebb.library-freshness-" + UUID().uuidString, preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let state = InstalledAppsState(preferences: preferences), app = ApplicationMetadata(name: "Studio", bundleId: "org.example.Studio", path: "/owned/Studio.app")
        let catalogue = ApplicationCatalogue(apps: [app], locations: ["/owned"], complete: true)
        state.replaceCatalogue(catalogue)
        let listing = state.listing, read = state.catalogueReadID, context = state.listContext
        state.replaceCatalogue(catalogue)
        XCTAssertTrue(state.listing === listing); XCTAssertNotEqual(state.catalogueReadID, read)
        XCTAssertEqual(state.listContext, context)
        state.filter = "Studio"
        XCTAssertTrue(state.listing === listing); XCTAssertEqual(state.listContext, context)
        state.filter = "Missing"
        XCTAssertTrue(state.listing.entries.isEmpty); XCTAssertNotEqual(state.listContext, context)
    }
}
