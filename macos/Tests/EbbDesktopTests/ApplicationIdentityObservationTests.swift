import Combine
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ApplicationIdentityObservationTests: XCTestCase {
    private let old = ApplicationMetadata(name: "Studio before update", bundleId: "org.example.Studio", version: "1.0.0", path: "/owned/Studio.app", metadataRevision: "old-observation")
    private let current = ApplicationMetadata(name: "Studio after update", bundleId: "org.example.Studio", version: "1.0.0", path: "/owned/Studio.app", metadataRevision: "new-observation")
    private func report(_ app: ApplicationMetadata, revision: String) -> ApplicationInspectionReport {
        let item = ApplicationEmbeddedComponents.Item(name: "Studio Login Helper", bundleId: "org.example.Login",
            path: app.path + "/Contents/Library/LoginItems/Studio Login Helper.app", kind: "login-item")
        let child = ApplicationEmbeddedComponents.Item(name: "Nested Renderer", bundleId: "org.example.Renderer",
            path: item.path + "/Contents/XPCServices/Renderer.xpc", kind: "xpc-service", parentPath: item.path)
        return ApplicationInspectionReport(application: app, locations: [], complete: true,
            signature: ApplicationSignature(state: "recorded", metadataChecked: true, identifier: "org.example.OldSigning", team: "OLDTEAM", groups: ["group.org.example.Old"]),
            catalogueRevision: revision, components: .init(items: [item, child], complete: false))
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
            XCTAssertEqual(observation.components, checked.report.components)
            XCTAssertEqual(observation.app.metadataRevision, "old-observation")
        }
        XCTAssertFalse(AppInspectionPhase.ready(checked).identity(for: old).isPrevious)
        let another = ApplicationMetadata(name: "Other", bundleId: "org.example.Other", path: "/owned/Other.app")
        XCTAssertNil(AppInspectionPhase.ready(checked).identity(for: another).signature)
        XCTAssertNil(AppInspectionPhase.ready(checked).identity(for: another).components)
    }

    func testComponentsFitTheAppDetailsPanelAndShowIncompleteEvidence() throws {
        for dark in [false, true] {
            let observation = ApplicationIdentityObservation.previous(report(old, revision: "old"))
            let view = ApplicationIdentityDetails(observation: observation, section: .components)
                .environment(\.colorScheme, dark ? .dark : .light)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 450, height: 390))
            defer { window.contentView = nil }
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"],
               let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let url = URL(fileURLWithPath: directory).appendingPathComponent("nested-components-\(dark ? "dark" : "light").png")
                try bitmap.representation(using: .png, properties: [:])?.write(to: url)
            }
            let labels = ["Components", "Earlier check", "Nested Renderer", "Inside Studio Login Helper", "Some components"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels {
                XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label)))
            }
        }
    }

    func testGameFolderRequiresOneMatchingLibraryAndManifest() {
        func folder(_ path: String, check: String = "checked") -> URL? {
            ApplicationIdentityDetails.gameFolder(.init(appId: "12345", manifestPath: "/Games/steamapps/appmanifest_12345.acf",
                                                       gamePath: path, libraryCheck: check))
        }
        let expected = "/Games/steamapps/common/Studio"
        XCTAssertEqual(folder(expected)?.path, expected)
        XCTAssertNil(folder(expected, check: "partial"))
        XCTAssertNil(folder(expected, check: "multiple"))
        XCTAssertNil(folder("/Other/steamapps/common/Studio"))
        XCTAssertNil(folder("/Games/steamapps/common/../Elsewhere"))
    }

    func testSteamShortcutDetailsShowTheExactGameAndKeepEarlierEvidenceDated() throws {
        let shortcut = ApplicationSteamShortcut(appId: "12345", manifestPath: "/owned/Steam/appmanifest_12345.acf",
                                                gamePath: "/owned/Steam/common/Studio")
        let report = ApplicationInspectionReport(application: old, locations: [], complete: true, steamShortcut: shortcut)
        let checked = try ready(report)
        let observation = AppInspectionPhase.expired(checked).identity(for: current)
        XCTAssertEqual(observation.steamShortcut, shortcut)
        XCTAssertEqual(try JSONDecoder().decode(ApplicationInspectionReport.self, from: JSONEncoder().encode(report)).steamShortcut, shortcut)
        for dark in [false, true] {
            let view = ApplicationIdentityDetails(observation: observation, isDemo: true)
                .environment(\.colorScheme, dark ? .dark : .light)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 450, height: 390))
            defer { window.contentView = nil }
            let labels = ["Steam shortcut", "Earlier check", "Steam app ID", "12345", "Game folder"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label))) }
        }
    }

    func testSteamShortcutDetailsDistinguishConflictAndIncompleteLibraryChecks() throws {
        let cases = [
            ("multiple", ["Multiple Steam libraries match", "active installation"]),
            ("partial", ["Some Steam libraries", "be verified"]),
            ("checked", ["No installation was verified", "Steam app ID"])
        ]
        for (check, notes) in cases {
            let evidence = ApplicationSteamShortcut(appId: "12345", libraryCheck: check)
            let report = ApplicationInspectionReport(application: old, locations: [], complete: true, steamShortcut: evidence)
            let roundTrip = try JSONDecoder().decode(ApplicationInspectionReport.self, from: JSONEncoder().encode(report))
            XCTAssertEqual(roundTrip.steamShortcut, evidence)
            let view = ApplicationIdentityDetails(observation: .checked(roundTrip), isDemo: true)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 450, height: 390))
            defer { window.contentView = nil }
            let frames = try RenderedViewText.frames(in: host, labels: notes + ["Game folder", "Matching manifest"])
            for note in notes { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[note], check))) }
            XCTAssertNil(frames["Game folder"])
            XCTAssertNil(frames["Matching manifest"])
        }
    }

    func testIncompleteCatalogueAbsenceKeepsACheckAndAnObservedReplacementRetiresIt() async throws {
        let state = AppInspectionState()
        let client = AppInspectionFixtureClient(report: report(old, revision: "catalogue-before"))
        let ready = expectation(description: "Initial observation is ready")
        let observation = state.$phase.sink { if $0.ready != nil { ready.fulfill() } }
        state.inspect(old, client: client, paths: [])
        await fulfillment(of: [ready], timeout: 2)
        observation.cancel()
        let firstID = try XCTUnwrap(state.phase.ready?.id)
        XCTAssertNil(state.reconcileCatalogue(.init(apps: [], complete: false, revision: "partial"), previous: old))
        XCTAssertEqual(state.phase.ready?.id, firstID)
        XCTAssertEqual(state.reconcileCatalogue(.init(apps: [current], complete: false, revision: "observed-change"), previous: old), current)
        XCTAssertNil(state.phase.displayed)
        XCTAssertTrue(state.selected.isEmpty)
        await state.stop()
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
