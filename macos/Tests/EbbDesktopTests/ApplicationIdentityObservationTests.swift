import Combine
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class ApplicationIdentityObservationTests: XCTestCase {
    private let old = ApplicationMetadata(name: "Studio before update", bundleId: "org.example.Studio", version: "1.0.0", path: "/owned/Studio.app", metadataRevision: "old-observation")
    private let current = ApplicationMetadata(name: "Studio after update", bundleId: "org.example.Studio", version: "1.0.0", path: "/owned/Studio.app", metadataRevision: "new-observation")
    private func report(_ app: ApplicationMetadata, revision: String) -> ApplicationInspectionReport {
        ApplicationInspectionReport(application: app, locations: [], complete: true, signature: ApplicationSignature(state: "recorded", metadataChecked: true, identifier: "org.example.OldSigning", team: "OLDTEAM", groups: ["group.org.example.Old"]), catalogueRevision: revision)
    }
    private func ready(_ report: ApplicationInspectionReport) throws -> AppInspectionReady {
        try XCTUnwrap(AppInspectionReady(ApplicationInspection(id: UUID().uuidString, path: report.application.path, state: "ready", created: Date().ISO8601Format(), expires: Date().addingTimeInterval(300).ISO8601Format(), report: report)))
    }
    func testOldSignaturesStayPairedWithTheirOwnVersionAndObservation() throws {
        let checked = try ready(report(old, revision: "catalogue-before"))
        for phase in [AppInspectionPhase.expired(checked), .refreshing(checked)] {
            let observation = phase.identity(for: current)
            XCTAssertTrue(observation.isPrevious)
            XCTAssertEqual(observation.app, old)
            XCTAssertEqual(observation.signature?.team, "OLDTEAM")
            XCTAssertEqual(observation.app.metadataRevision, "old-observation")
        }
        XCTAssertFalse(AppInspectionPhase.ready(checked).identity(for: old).isPrevious)
        let another = ApplicationMetadata(name: "Other", bundleId: "org.example.Other", path: "/owned/Other.app")
        XCTAssertNil(AppInspectionPhase.ready(checked).identity(for: another).signature)
    }
    func testMatchingCatalogueKeepsAFreshCheckAndOtherAppChangesExpireIt() async throws {
        let capture = report(current, revision: "catalogue-current"), state = AppInspectionState()
        let client = AppInspectionFixtureClient(report: capture), settled = expectation(description: "Owned report is ready")
        let observation = state.$phase.sink { if $0.ready != nil { settled.fulfill() } }
        state.inspect(current, client: client, paths: [])
        await fulfillment(of: [settled], timeout: 2); observation.cancel()
        let id = try XCTUnwrap(state.phase.ready?.id)
        state.reconcileCatalogue(ApplicationCatalogue(apps: [current], complete: true, revision: "catalogue-current"), previous: old)
        XCTAssertEqual(state.phase.ready?.id, id, "The newly read catalogue can catch up with an already fresh inspection")
        let other = ApplicationMetadata(name: "Other", bundleId: "org.example.Other", path: "/owned/Other.app")
        state.reconcileCatalogue(ApplicationCatalogue(apps: [current, other], complete: true, revision: "catalogue-changed"), previous: current)
        XCTAssertNil(state.phase.ready)
        XCTAssertTrue(state.phase.identity(for: current).isPrevious)
        await state.stop()
    }
}
