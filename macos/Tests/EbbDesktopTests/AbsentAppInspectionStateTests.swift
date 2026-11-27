import Combine
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class AbsentAppInspectionStateTests: XCTestCase {
    private let app = ApplicationMetadata(name: "Historical Studio", bundleId: "org.example.Studio", path: "/Applications/Studio.app")
    private let dataPath = "/Users/sample/Library/Caches/org.example.Studio"

    private func check(_ state: AppInspectionState, client: AppInspectionFixtureClient, selection: ApplicationPresenceSelection) async {
        let ready = expectation(description: "Fresh observed data ready")
        let observation = state.$phase.sink { if $0.ready != nil { ready.fulfill() } }
        state.inspect(app, presence: selection, client: client)
        await fulfillment(of: [ready], timeout: 2)
        observation.cancel()
    }

    func testObservedDataStartsEmptyPreservesExplicitRecheckChoiceAndResetsForNewCycle() async throws {
        let report = ApplicationInspectionReport(application: app, locations: [ApplicationInspectionLocation(path: dataPath, relation: "identifier", role: "data", state: "measured", bytes: 4096, alloc: 4096, observationRevision: "historical-cache")], complete: true, applicationMissing: true)
        let client = AppInspectionFixtureClient(report: report), state = AppInspectionState()
        let first = ApplicationPresenceSelection(session: String(repeating: "a", count: 32), candidate: String(repeating: "b", count: 32))
        await check(state, client: client, selection: first)
        XCTAssertTrue(state.selected.isEmpty)
        XCTAssertEqual(state.phase.ready?.inventory.removablePaths, [dataPath])
        state.selected = [dataPath]
        state.needsRecheck(id: try XCTUnwrap(state.phase.ready).id)
        await check(state, client: client, selection: first)
        XCTAssertEqual(state.selected, [dataPath])
        state.needsRecheck(id: try XCTUnwrap(state.phase.ready).id)
        await check(state, client: client, selection: ApplicationPresenceSelection(session: first.session, candidate: String(repeating: "c", count: 32)))
        XCTAssertTrue(state.selected.isEmpty)
        let requests = await client.startedRequests()
        XCTAssertTrue(requests.allSatisfy { $0.path == nil && $0.paths.isEmpty && $0.presence != nil })
        await state.stop()
    }

    func testUnexpectedLiveReportCannotGrantObservedDataSelection() async {
        let report = ApplicationInspectionReport(application: app, locations: [ApplicationInspectionLocation(path: dataPath, role: "data", state: "measured", bytes: 4096, alloc: 4096)], complete: true)
        let client = AppInspectionFixtureClient(report: report), state = AppInspectionState()
        let failed = expectation(description: "Mismatched inspection mode refused")
        let observation = state.$phase.sink { if case .failed = $0 { failed.fulfill() } }
        state.inspect(app, presence: ApplicationPresenceSelection(session: String(repeating: "a", count: 32), candidate: String(repeating: "b", count: 32)), client: client)
        await fulfillment(of: [failed], timeout: 2)
        XCTAssertNil(state.phase.ready); XCTAssertTrue(state.selected.isEmpty)
        await client.waitForCancellations(1)
        await state.stop(); observation.cancel()
    }

    func testAlreadyRetiredServerOwnerCountsAsReleasedAndDoesNotBlockNextInspection() async {
        let report = ApplicationInspectionReport(application: app, locations: [], complete: true)
        let client = AppInspectionFixtureClient(report: report, cancelGone: true), state = AppInspectionState()
        let ready = expectation(description: "Live check ready")
        let observation = state.$phase.sink { if $0.ready != nil { ready.fulfill() } }
        state.inspect(app, client: client, paths: [])
        await fulfillment(of: [ready], timeout: 2); observation.cancel()
        await state.stop()
        if case .idle = state.phase {} else { XCTFail("HTTP 410 retained a false retirement failure") }
        let next = expectation(description: "Next check admitted after owner retirement")
        let second = state.$phase.sink { if $0.ready != nil { next.fulfill() } }
        state.inspect(app, client: client, paths: [])
        await fulfillment(of: [next], timeout: 2)
        await state.stop(); second.cancel()
    }
}
