import EbbCore
import EbbRuntime
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class SpotlightMaintenanceStateTests: XCTestCase {
    private func fixture(_ body:(URL,SpotlightFolder) async throws -> Void) async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("ebb-spotlight-state-"+UUID().uuidString).resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:root)}
        let service=MaintenanceService(environment:[:]);let folder=try await service.reviewSpotlightFolder(root)
        try await body(root,folder)
    }
    private func store(_ state:MaintenanceState,demo:Bool=false)->EbbStore {
        let store=EbbStore(maintenanceState:state);store.section = .maintenance
        store.status=Status(version:"0.8.29",scan:ScanState(running:false),defaultRoot:"/scan",fullDiskAccess:true,access:Access(kind:"app"),askAvailable:false,sandboxed:demo)
        return store
    }
    func testResultsStayWithTheirOwnTaskAndDescribeARequestInsteadOfARepair() async throws {
        try await fixture {_,folder in
            let state=MaintenanceState(operation:{_ in}),store=store(state)
            await store.refreshFinderPreviews();let finder=state.phase
            await store.refreshSpotlightSearch(folder)
            guard case .completed=state.phase(for:.spotlightSearch) else{return XCTFail("Request did not complete")}
            XCTAssertEqual(state.phase,finder);XCTAssertEqual(state.lastSpotlightFolder,folder)
            XCTAssertTrue(state.phase(for:.spotlightSearch).message(for:.spotlightSearch).contains("may continue"));XCTAssertNil(store.busyAction)
        }
    }
    func testCancellationRemainsStoppedEvenWhenTheOperationReturnsLateWithoutThrowing() async throws {
        try await fixture {_,folder in
            let gate=ReviewResponseGate(endpoint:"spotlight"),state=MaintenanceState(operation:{_ in await gate.pause("spotlight")}),store=store(state)
            let task=Task{await store.refreshSpotlightSearch(folder)};await gate.waitUntilHeld();state.requestStop()
            XCTAssertEqual(state.phase(for:.spotlightSearch),.stopping)
            await gate.release();await task.value
            XCTAssertEqual(state.phase(for:.spotlightSearch),.stopped);XCTAssertEqual(state.phase,.idle);XCTAssertNil(store.busyAction)
        }
    }
    func testDemoUnknownAndBusyStatesCannotStartSpotlight() async throws {
        try await fixture {_,folder in
            let state=MaintenanceState(operation:{_ in XCTFail("Must not run")}),store=store(state,demo:true)
            await store.refreshSpotlightSearch(folder);store.status=nil;await store.refreshSpotlightSearch(folder)
            let busy=self.store(state);busy.busyAction="Scanning…";await busy.refreshSpotlightSearch(folder)
            XCTAssertEqual(state.phase(for:.spotlightSearch),.idle);XCTAssertNil(state.lastSpotlightFolder);XCTAssertEqual(busy.busyAction,"Scanning…")
        }
    }
    func testCanceledFolderPreparationCannotPresentAReviewLater() async throws {
        try await fixture {root,folder in
            let gate=ReviewResponseGate(endpoint:"folder"),state=MaintenanceState(operation:{_ in},reviewFolder:{_ in await gate.pause("folder");return folder})
            let task=Task{await state.prepareFolder(root)};await gate.waitUntilHeld();state.cancelFolderReview()
            await gate.release();await task.value
            XCTAssertNil(state.proposedFolder);XCTAssertFalse(state.preparingFolder);XCTAssertNil(state.folderReviewError)
        }
    }
    func testCallerCancellationClearsPreparationFeedbackWithoutAnError() async throws {
        try await fixture {root,folder in
            let gate=ReviewResponseGate(endpoint:"folder"),state=MaintenanceState(operation:{_ in},reviewFolder:{_ in await gate.pause("folder");return folder})
            let task=Task{await state.prepareFolder(root)};await gate.waitUntilHeld();task.cancel();await gate.release();await task.value
            XCTAssertNil(state.proposedFolder);XCTAssertFalse(state.preparingFolder);XCTAssertNil(state.folderReviewError)
        }
    }
    func testLeavingMaintenanceRetiresAPreparationAndItsReview() async throws {
        try await fixture {root,folder in
            let gate=ReviewResponseGate(endpoint:"folder"),state=MaintenanceState(operation:{_ in},reviewFolder:{_ in await gate.pause("folder");return folder}),store=store(state)
            let task=Task{await state.prepareFolder(root)};await gate.waitUntilHeld();store.section = .overview
            await gate.release();await task.value
            XCTAssertNil(state.proposedFolder);XCTAssertFalse(state.preparingFolder)
        }
    }
    func testLatestFolderReviewSurvivesAnOlderHeldPreparation() async throws {
        try await fixture {root,folder in
            let gate=ReviewResponseGate(endpoint:"folder")
            let state=MaintenanceState(operation:{_ in},reviewFolder:{url in if url.lastPathComponent=="held" {await gate.pause("folder")};return folder})
            let old=Task{await state.prepareFolder(root.appendingPathComponent("held"))};await gate.waitUntilHeld()
            await state.prepareFolder(root);XCTAssertEqual(state.proposedFolder,folder)
            await gate.release();await old.value;XCTAssertEqual(state.proposedFolder,folder);XCTAssertFalse(state.preparingFolder)
        }
    }
    func testPreparationFailureIsLocalAndExecutionCanStillBeRetried() async throws {
        try await fixture {root,folder in
            let state=MaintenanceState(operation:{_ in},reviewFolder:{_ in throw MaintenanceError.folderUnavailable}),store=store(state)
            await state.prepareFolder(root);XCTAssertNotNil(state.folderReviewError);XCTAssertNil(store.error)
            await store.refreshSpotlightSearch(folder);XCTAssertNil(state.folderReviewError)
            guard case .completed=state.phase(for:.spotlightSearch) else{return XCTFail("Failed preparation poisoned execution")}
        }
    }
    func testShutdownJoinsTheRequestAndKeepsLaterTasksReusable() async throws {
        try await fixture {_,folder in
            let started=expectation(description:"Spotlight began")
            let state=MaintenanceState(operation:{task in if task.kind == .spotlightSearch {started.fulfill();try await Task.sleep(nanoseconds:10_000_000_000)}}),store=store(state)
            let task=Task{await store.refreshSpotlightSearch(folder)};await fulfillment(of:[started],timeout:1);await store.stop();await task.value
            XCTAssertEqual(state.phase(for:.spotlightSearch),.stopped);XCTAssertNil(store.busyAction)
            await state.run();guard case .completed=state.phase else{return XCTFail("Shutdown left the state busy")}
        }
    }
    func testTheNativeRequestKeepsTheWorkspaceBusyEvenIfItsLabelIsRetired() async throws {
        try await fixture {_,folder in
            let gate=ReviewResponseGate(endpoint:"spotlight"),state=MaintenanceState(operation:{_ in await gate.pause("spotlight")}),store=store(state)
            let task=Task{await store.refreshSpotlightSearch(folder)};await gate.waitUntilHeld();store.busyAction=nil
            XCTAssertTrue(store.working)
            await gate.release();await task.value;XCTAssertFalse(store.working)
        }
    }

}
