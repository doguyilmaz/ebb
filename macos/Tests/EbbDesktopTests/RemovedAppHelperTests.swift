import AppKit
import Combine
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
final class RemovedAppHelperTests: XCTestCase {
    private let configuration = "/owned/Library/LaunchAgents/org.example.archive-worker.plist"

    private func item(_ app: ApplicationMetadata, status: BackgroundItemStatus = .targetUnavailable,
                      scope: BackgroundItemScope = .userAgents, references: [BackgroundApplicationReference]? = nil) -> BackgroundItem {
        BackgroundItem(path: configuration, label: "org.example.archive-worker", executable: app.path + "/Contents/MacOS/Worker",
                       scope: scope, status: status, applicationReferences: references)
    }

    func testProgramPathIsRequiredForHistoricalNavigation() {
        let app = AppPresenceFixtureClient.candidate().application
        XCTAssertEqual(RemovedAppHelper.applicationPath(for: item(app)), app.path)
        XCTAssertEqual(RemovedAppHelper.applicationPath(for: item(app, scope: .sharedAgents)), app.path)
        XCTAssertNil(RemovedAppHelper.applicationPath(for: item(app, scope: .systemDaemons)))
        XCTAssertNil(RemovedAppHelper.applicationPath(for: item(app, status: .targetFound)))
        XCTAssertNil(RemovedAppHelper.applicationPath(for: item(app, status: .unverified)))
        XCTAssertNil(RemovedAppHelper.applicationPath(for: item(app, references: [.argument(applicationPath: app.path),
                                                                                   .association(identifier: app.bundleId, resolvedPath: app.path)])))
        XCTAssertNil(RemovedAppHelper.applicationPath(for: item(app, references: [
            .ambiguousAssociation(identifier: app.bundleId, candidatePaths: [app.path, "/Volumes/Spare/Archive.app"], hasMore: false)
        ])))
    }

    func testReviewRequiresTheExactCurrentPrivateLaunchAgentProof() throws {
        let candidate = AppPresenceFixtureClient.candidate()
        let item = item(candidate.application)
        let helper = RemovedAppHelper(sessionID: "watch", candidateID: candidate.id, applicationPath: candidate.application.path, item: item)
        let observedAt = Date().ISO8601Format()
        func location(path: String? = nil, label: String? = nil, target: String? = nil, match: String = "verified-earlier",
                      registration: String = "not-registered", scope: String? = nil, shared: Bool = false) -> ApplicationInspectionLocation {
            ApplicationInspectionLocation(path: path ?? configuration, shared: shared, role: "data", state: "measured", bytes: 4096, alloc: 4096,
                launchAgent: .init(label: label ?? item.label, target: target ?? item.executable, targetKind: "program",
                                   match: match, observedAt: observedAt, registration: registration, scope: scope))
        }
        func inspection(_ locations: [ApplicationInspectionLocation], expired: Bool = false, missing: Bool = true) throws -> AppInspectionReady {
            let report = ApplicationInspectionReport(application: candidate.application, locations: locations, complete: true, applicationMissing: missing)
            return try XCTUnwrap(AppInspectionReady(.init(id: "owned-inspection", path: candidate.application.path, state: "ready",
                created: observedAt, expires: Date().addingTimeInterval(expired ? -1 : 360).ISO8601Format(), report: report)))
        }
        let good = location()
        let unrelated = location(path: configuration + ".backup")
        let review = try XCTUnwrap(helper.review(in: inspection([good, unrelated])))
        XCTAssertEqual(review.appPaths, [configuration])
        XCTAssertEqual(review.app, candidate.application.path)
        XCTAssertEqual(review.appInspection, "owned-inspection")
        XCTAssertEqual(review.source, "native-left-behind")
        XCTAssertTrue(review.paths.isEmpty)
        for locations in [[unrelated], [good, good], [location(label: item.label + ".other")], [location(target: "/owned/other")],
                          [location(match: "earlier-path")], [location(registration: "registered")],
                          [location(registration: "unknown")], [location(scope: "shared", shared: true)]] {
            XCTAssertNil(helper.review(in: try inspection(locations)))
        }
        XCTAssertNil(helper.review(in: try inspection([good], expired: true)))
        XCTAssertNil(helper.review(in: try inspection([good], missing: false)))
        let shared = RemovedAppHelper(sessionID: "watch", candidateID: candidate.id, applicationPath: candidate.application.path,
                                      item: self.item(candidate.application, scope: .sharedAgents))
        XCTAssertNil(shared.review(in: try inspection([good])))
    }

    func testNavigationRevalidatesTheHelperAndWatchAndPreservesAnEmptyRemovalSelection() async throws {
        let candidate = AppPresenceFixtureClient.candidate(1), other = AppPresenceFixtureClient.candidate(2, name: "Another studio")
        let matching = item(candidate.application)
        let unrelated = BackgroundItem(path: configuration + ".other", label: "other", executable: "/owned/bin/work",
                                       scope: .userAgents, status: .targetUnavailable, applicationReferences: [])
        let inventory = BackgroundInventorySnapshot(items: [matching, unrelated], unreadableSources: [], limited: false, checkedAt: Date())
        let background = BackgroundItemsState(read: { inventory }, check: { _ in
            XCTFail("Navigation must not check launchd"); return BackgroundWorkspaceFixture.launch()
        }, prepare: { action, item in
            XCTFail("Navigation must not prepare service changes"); return BackgroundWorkspaceFixture.review(action, item)
        }, perform: { _ in
            XCTFail("Navigation must not control a service"); return BackgroundWorkspaceFixture.launch()
        })
        let feed = AppLibraryFeedFixture()
        let removed = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        let backend = AppPresenceFixtureClient(initialCandidates: [candidate, other])
        let store = EbbStore(backgroundItemsState: background, removedApps: removed)
        store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: "owned-helper-navigation"))
        store.engineCapabilities = ["app-observation-review-v1"]
        store.watchesRemovedApps = true
        store.section = .background
        addTeardownBlock { await store.stop(); feed.continuation.finish() }
        let ready = expectation(description: "Watch ready")
        let observation = removed.$phase.sink { if $0 == .watching { ready.fulfill() } }
        removed.start(client: backend, paths: [])
        await fulfillment(of: [ready], timeout: 4)
        observation.cancel()
        let watch = try XCTUnwrap(removed.session?.id)
        await background.load()
        background.show(matching)
        removed.query = "Another studio"
        XCTAssertEqual(store.earlierApplication(for: matching)?.id, candidate.id)
        store.showEarlierApplication(for: matching, candidateID: candidate.id, sessionID: "old-watch")
        XCTAssertEqual(store.section, .background)
        background.show(unrelated)
        store.showEarlierApplication(for: matching, candidateID: candidate.id, sessionID: watch)
        XCTAssertEqual(store.section, .background)
        background.show(matching)
        store.showEarlierApplication(for: matching, candidateID: other.id, sessionID: watch)
        XCTAssertEqual(store.section, .background)
        store.showEarlierApplication(for: matching, candidateID: candidate.id, sessionID: watch)
        XCTAssertEqual(store.section, .apps)
        XCTAssertEqual(store.appsState.page, .leftovers)
        XCTAssertEqual(removed.selected?.id, candidate.id)
        XCTAssertEqual(removed.helper?.item.path, configuration)
        XCTAssertEqual(removed.query, "")
        XCTAssertTrue(store.appInspection.selected.isEmpty)
        XCTAssertNil(store.reviewPlan)
        let presence = try XCTUnwrap(removed.selection)
        let configuration = ApplicationInspectionLocation(path: matching.path, role: "data", state: "measured", bytes: 4096, alloc: 4096,
            launchAgent: .init(label: matching.label, target: matching.executable, targetKind: "program", match: "verified-earlier",
                               observedAt: Date().ISO8601Format(), registration: "not-registered"))
        let report = ApplicationInspectionReport(application: candidate.application, locations: [configuration], complete: true, applicationMissing: true)
        let inspectionClient = AppInspectionFixtureClient(report: report)
        let loaded = expectation(description: "Current helper check")
        let inspection = store.appInspection.$phase.sink { if $0.ready != nil { loaded.fulfill() } }
        store.appInspection.inspect(candidate.application, presence: presence, client: inspectionClient)
        await fulfillment(of: [loaded], timeout: 4)
        inspection.cancel()
        let entry = try XCTUnwrap(removed.selected)
        for appearance in [ColorScheme.light, .dark] {
            let (host, window) = AppLibraryFixture.mount(RemovedAppDetail(store: store, entry: entry).buttonStyle(EbbButtonStyle())
                .environment(\.colorScheme, appearance).background(EbbTheme.paper), size: .init(width: 569, height: 540),
                appearance: NSAppearance(named: appearance == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let regions: [(CGFloat, CGFloat, [String])] = [
                (218, 68, ["Trash review", "Review helper file"]),
                (452, 88, ["selected", "Review selected files"])
            ]
            for (top, height, labels) in regions {
                let region = CGRect(x: 0, y: host.isFlipped ? top : host.bounds.height - top - height, width: host.bounds.width, height: height)
                let frames = try RenderedViewText.frames(in: host, labels: labels, region: region)
                for label in labels { XCTAssertNotNil(frames[label], label) }
            }
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
                    to: URL(fileURLWithPath: directory).appendingPathComponent("earlier-helper-\(appearance == .dark ? "dark" : "light").png"))
            }
        }
        XCTAssertTrue(store.appInspection.selected.isEmpty)
        XCTAssertNil(store.reviewPlan)
        removed.selectedID = other.id
        XCTAssertNil(removed.helper)
    }
}
