import AppKit
import Combine
import EbbCore
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppInspectionWorkspaceTests: XCTestCase {
    private let app = ApplicationMetadata(name: "Archive Studio", bundleId: "com.example.Studio", path: "/Applications/Archive Studio.app", systemProtected: false)

    func testCheckingAnotherSpellingDropsTheEarlierDraftAndRejectsItsReport() async throws {
        let first = ApplicationMetadata(name: "Studio", bundleId: "example.studio", path: "/Caf\u{e9}/Studio.app")
        let second = ApplicationMetadata(name: first.name, bundleId: first.bundleId, path: "/Cafe\u{301}/Studio.app")
        let store = EbbStore()
        store.section = .apps
        store.appsState.replaceCatalogue(.init(apps: [first, second], complete: true))
        store.appsState.selectApp(first.path)
        let report = ApplicationInspectionReport(application: first, locations: [
            .init(path: first.path, role: "application", state: "measured", bytes: 12, alloc: 12)
        ], complete: true)
        let client = AppInspectionFixtureClient(report: report)
        let state = store.appInspection
        let ready = expectation(description: "First installation checked")
        let observer = state.$phase.sink { if $0.ready != nil { ready.fulfill() } }
        state.inspect(first, client: client, paths: [])
        await fulfillment(of: [ready], timeout: 3)
        observer.cancel()
        let review = PlanRequest(app: first.path, appPaths: [first.path], appInspection: try XCTUnwrap(state.phase.ready?.id), source: "native-apps")
        XCTAssertTrue(store.ownsAppReview(review, entry: .live(first)))
        store.appsState.selectApp(second.path)
        XCTAssertFalse(store.ownsAppReview(review, entry: .live(second)))
        let rejected = expectation(description: "Service returned the first installation for the second request")
        let watch = state.$phase.sink { if case .catalogueChanged = $0 { rejected.fulfill() } }
        state.inspect(second, client: client, paths: [])
        XCTAssertNil(state.phase.displayed)
        XCTAssertTrue(state.selected.isEmpty)
        await fulfillment(of: [rejected], timeout: 3)
        watch.cancel()
        XCTAssertNil(state.phase.ready)
        await store.stop()
    }

    func testAmbiguousFileRowsStayReadableAndUnaffectedFilesCanStillBeReviewed() throws {
        let paths = ["/Caf\u{e9}", "/Cafe\u{301}", "/Separate"]
        let locations = paths.map {
            ApplicationInspectionLocation(path: $0, relation: "identifier", role: "data", state: "measured",
                                          bytes: 4, alloc: 4, observationRevision: "test")
        }
        let report = ApplicationInspectionReport(application: app, locations: locations, complete: true)
        let ready = try XCTUnwrap(AppInspectionReady(.init(id: "fixture", path: app.path, state: "ready",
            created: "", expires: "2100-01-01T00:00:00Z", report: report)))
        XCTAssertEqual(ready.keptCount, 2)
        XCTAssertEqual(ready.inventory.removablePaths, [paths[2]])
        let kept = AppKeptFilesPresentation(report: ready.report, query: "")
        for path in paths.prefix(2) {
            XCTAssertTrue(FilePathKey.matches(kept.selected(path)?.path, path))
            let node = try XCTUnwrap(ready.inventory.file(at: path))
            XCTAssertNotNil(node.keptReason)
            XCTAssertNil(ready.inventory.changingSelection([], file: node, included: true))
        }
        let saved = InstalledApp(name: app.name, bundleId: app.bundleId, path: app.path, bytes: 12, alloc: 12,
            apple: false, rootOwned: false, executable: "Studio", leftovers: paths.map { .init(path: $0, bytes: 4, alloc: 4) })
        let inventory = AppFileInventory(app: saved)
        XCTAssertEqual(inventory.removablePaths, [app.path, paths[2]])
        for path in paths.prefix(2) { XCTAssertNotNil(inventory.file(at: path)?.keptReason) }
        let other = ApplicationMetadata(name: app.name, bundleId: app.bundleId, path: "/Other/Studio.app")
        let contradictory = ApplicationInspectionReport(application: other, locations: [
            .init(path: app.path, role: "application", state: "measured", bytes: 10, alloc: 10)
        ], complete: true)
        XCTAssertFalse(contradictory.forRemovalReview().locations[0].canSelectForRemoval)
    }

    func testRunningAppWithOnlyKeptFilesExplainsTheResultWithoutAskingToQuit() async throws {
        let kept = ApplicationInspectionLocation(path: app.path, role: "application", state: "kept",
                                                 reason: "Protected by your settings")
        for complete in [true, false] {
            let store = EbbStore()
            let client = AppInspectionFixtureClient(report: .init(application: app, locations: [kept], complete: complete))
            let ready = expectation(description: "Kept files checked")
            let observer = store.appInspection.$phase.sink { if $0.ready != nil { ready.fulfill() } }
            store.appInspection.inspect(app, client: client, paths: [])
            await fulfillment(of: [ready], timeout: 3)
            observer.cancel()
            let view = LiveInstalledAppDetail(store: store, activity: AppActivity(runningPaths: [app.path]), app: app)
                .buttonStyle(EbbButtonStyle()).environment(\.colorScheme, .light).background(EbbTheme.paper)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 610, height: 540),
                                                         appearance: NSAppearance(named: .aqua))
            defer { window.contentView = nil }
            let title = complete ? "Files checked" : "Partial result"
            let message = complete ? "All checked files stay on your Mac" : "No files available for removal"
            let labels = try RenderedViewText.frames(in: host, labels: [title, message, "1 protected", "Quit app", "Ready to review"])
            for text in [title, message, "1 protected"] { XCTAssertNotNil(labels[text], text) }
            XCTAssertNil(labels["Quit app"])
            XCTAssertNil(labels["Ready to review"])
            XCTAssertTrue(store.appInspection.selected.isEmpty)
            await store.stop()
        }
    }

    func testMismatchedReadyReportRequestsCatalogueRefreshWithoutPublishingItsFiles() async throws {
        let store = try OverviewFixture.store()
        store.section = .apps
        let original = ApplicationMetadata(name: app.name, bundleId: app.bundleId, version: "1.0.0", path: app.path, metadataRevision: "first")
        let replacement = ApplicationMetadata(name: "Render Studio", bundleId: "com.example.Render", version: "1.0.0", path: app.path, metadataRevision: "second")
        let report = ApplicationInspectionReport(application: replacement, locations: [
            .init(path: replacement.path, role: "application", state: "measured", bytes: 4096, alloc: 4096)
        ], complete: true)
        let client = AppInspectionFixtureClient(report: report)
        let state = store.appInspection
        store.appsState.replaceCatalogue(.init(apps: [original], complete: true))
        addTeardownBlock { await store.stop() }
        let changed = expectation(description: "Older helper returned a report for a different app")
        let observation = state.$phase.sink { if case .catalogueChanged = $0 { changed.fulfill() } }
        state.inspect(original, client: client, paths: [])
        await fulfillment(of: [changed], timeout: 3); observation.cancel()
        await client.waitForCancellations(1)
        let requests = await client.startedRequests()
        XCTAssertEqual(requests.first?.expectedMetadataRevision, original.metadataRevision)
        XCTAssertNil(state.phase.displayed)
        XCTAssertTrue(state.selected.isEmpty)
        XCTAssertFalse(store.ownsAppReview(.init(app: original.path, appPaths: [original.path], appInspection: requests.first?.id, source: "native-apps"), entry: .live(original)))

        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let view = LiveInstalledAppDetail(store: store, activity: AppActivity(runningPaths: []), app: original)
                .buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 720, height: 610),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let labels = try RenderedViewText.frames(in: host, labels: ["App changed since it was listed", "Refresh library", "Ready to review", "Render Studio"])
            XCTAssertNotNil(labels["App changed since it was listed"])
            XCTAssertNotNil(labels["Refresh library"])
            XCTAssertNil(labels["Ready to review"])
            XCTAssertNil(labels["Render Studio"])
            if let directory = ProcessInfo.processInfo.environment["EBB_APP_IDENTITY_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory)
                    .appendingPathComponent("app-check-location-changed-\(appearance).png"))
            }
        }
        let newCatalogue = ApplicationCatalogue(apps: [replacement], complete: true)
        store.appsState.replaceCatalogue(newCatalogue)
        XCTAssertEqual(state.reconcileCatalogue(newCatalogue, previous: original), replacement)
        let ready = expectation(description: "The current catalogue app completes its own check")
        let fresh = state.$phase.sink { if $0.ready?.report.application == replacement { ready.fulfill() } }
        state.inspect(replacement, client: client, paths: [])
        await fulfillment(of: [ready], timeout: 3); fresh.cancel()
        XCTAssertEqual(state.phase.ready?.inventory.removablePaths, [replacement.path])
    }

    func testLiveCatalogueLoadsWithoutAScanAndKeepsUnknownSizesDistinct() async throws {
        let token = "live-apps-" + UUID().uuidString
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let catalogue = ApplicationCatalogue(apps: [app], complete: true)
        await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/apps/catalogue", data: try JSONEncoder().encode(catalogue))
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config); defer { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        let store = EbbStore(); store.connection = .ready(client); store.engineCapabilities = ["direct-app-inspection-v1"]
        store.section = .apps
        await store.load()
        XCTAssertNil(store.status?.last)
        XCTAssertEqual(store.appsState.listing.entries.map(\.path), [app.path])
        XCTAssertNil(store.appsState.listing.entries.first?.measuredBytes)
        XCTAssertTrue(store.apps.isEmpty)
        let cell = InstalledAppListCell(); cell.configure(entry: .live(app), running: false)
        XCTAssertFalse(cell.detail.stringValue.contains("0 B"))
        await store.stop(); await ReviewFixtureTransport.shared.unregister(token)
    }

    func testSelectionCancelsBeforeLostStartAcknowledgementAndDrainsBeforeNextStart() async {
        let client = AppInspectionFixtureClient(holdFirstStart: true)
        let state = AppInspectionState()
        state.inspect(app, client: client, paths: [])
        await client.waitForStarts(1)
        let next = ApplicationMetadata(name: "Second", bundleId: "com.example.Second", path: "/Applications/Second.app")
        await client.setReport(.init(application: next, locations: [], complete: true))
        let ready = expectation(description: "Only the latest selection publishes")
        let observation = state.$phase.sink { phase in if phase.ready?.report.application.path == next.path { ready.fulfill() } }
        state.inspect(next, client: client, paths: [])
        await client.waitForCancellations(1)
        let beforeRelease = await client.startedRequests()
        XCTAssertEqual(beforeRelease.count, 1, "The next job waits for the retired start/cleanup")
        await client.releaseStart()
        await fulfillment(of: [ready], timeout: 2)
        let requests = await client.startedRequests()
        XCTAssertEqual(requests.count, 2); XCTAssertNotEqual(requests[0].id, requests[1].id)
        XCTAssertEqual(state.phase.ready?.report.application.path, next.path)
        await state.stop(); withExtendedLifetime(observation) {}
    }

    func testRecheckRetainsItsNativeRowsAndEditedSelectionButKeepsUnknownSharedData() async throws {
        let client = AppInspectionFixtureClient(), state = AppInspectionState()
        let first = expectation(description: "First inspection")
        let observation = state.$phase.sink { if $0.ready != nil { first.fulfill() } }
        state.inspect(app, client: client, paths: [])
        await fulfillment(of: [first], timeout: 2); observation.cancel()
        let original = try XCTUnwrap(state.phase.ready)
        let zero = "/Users/sample/Library/Caches/com.example.Studio"
        XCTAssertTrue(original.inventory.removablePaths.contains(zero))
        XCTAssertEqual(original.inventory.bytesByPath[zero], 0)
        let group = try XCTUnwrap(original.inventory.roots.first { $0.title == "Containers" })
        XCTAssertNil(group.bytes); XCTAssertTrue(group.removablePaths.isEmpty)
        state.selected = [zero]
        await client.holdNextWaits()
        state.inspect(app, client: client, paths: [])
        XCTAssertTrue(state.phase.isBusy)
        XCTAssertTrue(state.phase.displayed?.inventory.roots.first === original.inventory.roots.first)
        let second = expectation(description: "Rechecked selection")
        let secondObservation = state.$phase.sink { if $0.ready != nil { second.fulfill() } }
        await client.waitForStarts(2); await client.releaseWaits()
        await fulfillment(of: [second], timeout: 2)
        XCTAssertEqual(state.selected, [zero])
        await state.stop(); withExtendedLifetime(secondObservation) {}
    }

    func testOpenReviewLocksAVisibleAppRowBeforeAndAfterTheNextLayout() async throws {
        let store = try OverviewFixture.store()
        store.section = .apps
        store.appsState.replaceCatalogue(.init(apps: [app], complete: true))
        store.appsState.selectApp(app.path)
        let client = AppInspectionFixtureClient(report: .init(application: app, locations: [
            .init(path: app.path, role: "application", state: "measured", bytes: 1024, alloc: 1024, observationRevision: "original")
        ], complete: true))
        addTeardownBlock { await store.stop() }
        let ready = expectation(description: "App files checked")
        let observer = store.appInspection.$phase.sink { if $0.ready != nil { ready.fulfill() } }
        store.appInspection.inspect(app, client: client, paths: [])
        await fulfillment(of: [ready], timeout: 3)
        observer.cancel()
        let node = try XCTUnwrap(store.appInspection.phase.ready?.inventory.file(at: app.path))
        store.appInspection.selected = []
        let (host, window) = AppLibraryFixture.mount(
            LiveInstalledAppDetail(store: store, activity: AppActivity(runningPaths: []), app: app),
            size: CGSize(width: 610, height: 540))
        defer { window.contentView = nil }
        let table = try XCTUnwrap(outline(in: host))
        let coordinator = try XCTUnwrap(table.dataSource as? AppFilesOutlineCoordinator)
        coordinator.toggle(node)
        XCTAssertEqual(store.appInspection.selected, [app.path])
        store.reviewPlan = Plan(id: "existing", created: "", expires: "2099-01-01T00:00:00Z", source: "ui", needsApproval: true)
        coordinator.toggle(node)
        XCTAssertEqual(store.appInspection.selected, [app.path], "A pending native input must respect the open review")
        host.layoutSubtreeIfNeeded()
        XCTAssertFalse(coordinator.selectionEnabled)
        store.reviewPlan = nil
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(coordinator.selectionEnabled)
        coordinator.toggle(node)
        XCTAssertTrue(store.appInspection.selected.isEmpty)
        XCTAssertTrue(outline(in: host) === table)
    }

    func testReturningToAnAppShowsItsEarlierFilesUntilTheNewCheckFinishes() async throws {
        let client = AppInspectionFixtureClient()
        let store = EbbStore()
        let state = store.appInspection
        let app = ApplicationMetadata(name: self.app.name, bundleId: self.app.bundleId, version: "2.3.1", path: self.app.path,
            metadataRevision: String(repeating: "a", count: 64))
        let next = ApplicationMetadata(name: "Second", bundleId: "com.example.Second", path: "/Applications/Second.app",
            metadataRevision: String(repeating: "b", count: 64))
        let cache = "/Users/sample/Library/Caches/com.example.Studio"
        addTeardownBlock { await store.stop() }

        func report(_ selected: ApplicationMetadata) -> ApplicationInspectionReport {
            .init(application: selected, locations: [
                .init(path: selected.path, role: "application", state: "measured", bytes: 4096, alloc: 4096, observationRevision: selected.bundleId),
                .init(path: selected.path == app.path ? cache : "/Users/sample/Library/Caches/com.example.Second",
                      relation: "identifier", role: "data", state: "measured", bytes: 8192, alloc: 8192, observationRevision: selected.bundleId)
            ], complete: true)
        }

        func inspect(_ selected: ApplicationMetadata) async {
            await client.setReport(report(selected))
            let ready = expectation(description: selected.path)
            let observer = state.$phase.dropFirst().sink {
                if $0.ready?.report.application.path == selected.path { ready.fulfill() }
            }
            state.inspect(selected, client: client, paths: [])
            await fulfillment(of: [ready], timeout: 3)
            observer.cancel()
        }

        await inspect(app)
        let original = try XCTUnwrap(state.phase.ready)
        state.selected = [cache]
        var editable = true
        let firstDraft = state.selectionBinding(for: original.id) { editable }
        editable = false
        firstDraft.wrappedValue = [app.path]
        XCTAssertEqual(state.selected, [cache])
        editable = true
        await inspect(next)
        await client.setReport(report(app))
        await client.holdNextWaits()
        state.inspect(app, client: client, paths: [])
        XCTAssertTrue(state.isBusy)
        XCTAssertNil(state.phase.ready)
        XCTAssertEqual(state.phase.displayed?.id, original.id)
        XCTAssertEqual(state.phase.displayed?.checkTime, original.checkTime)
        XCTAssertEqual(state.selected, [cache])
        XCTAssertFalse(store.ownsAppReview(.init(app: app.path, appInspection: original.id, source: "native-apps"), entry: nil))

        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
            let content = LiveInstalledAppDetail(store: store, activity: AppActivity(runningPaths: []), app: app)
                .environment(\.colorScheme, scheme).background(EbbTheme.paper)
            let (host, window) = AppLibraryFixture.mount(content, size: CGSize(width: 740, height: 540),
                appearance: NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let labels = ["Earlier check", "Rechecking your selection"]
            let text = try RenderedViewText.frames(in: host, labels: labels)
            XCTAssertNotNil(text["Earlier check"])
            XCTAssertNotNil(text["Rechecking your selection"])
            let coordinator = outline(in: host)?.dataSource as? AppFilesOutlineCoordinator
            XCTAssertEqual(coordinator?.selectionEnabled, false)
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: rep)
                let path = URL(fileURLWithPath: directory).appendingPathComponent("return-to-app-\(appearance).png")
                try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: path)
            }
        }

        let rechecked = expectation(description: "New check owns the same visible app")
        let observer = state.$phase.sink {
            if let ready = $0.ready, ready.report.application.path == app.path { rechecked.fulfill() }
        }
        await client.waitForStarts(3)
        await client.releaseWaits()
        await fulfillment(of: [rechecked], timeout: 3)
        observer.cancel()
        let fresh = try XCTUnwrap(state.phase.ready)
        XCTAssertNotEqual(fresh.id, original.id)
        firstDraft.wrappedValue = [app.path]
        XCTAssertEqual(state.selected, [cache], "An old row must not change the new draft, even for the same path")
        let newDraft = state.selectionBinding(for: fresh.id) { true }
        newDraft.wrappedValue = ["/not-in-this-check"]
        XCTAssertEqual(state.selected, [cache])
        newDraft.wrappedValue = [app.path]
        XCTAssertEqual(state.selected, [app.path])
    }

    func testLibraryReloadRetiresTheOldCheckWhenAnAppChangesAtTheSamePath() async throws {
        let original = ApplicationMetadata(name: app.name, bundleId: app.bundleId, version: "2.3.1", path: app.path,
            metadataRevision: "original")
        let replacement = ApplicationMetadata(name: "Render Studio", bundleId: "com.example.Render", version: "1.0.0", path: app.path,
            metadataRevision: "replacement")
        let oldCache = "/Users/sample/Library/Caches/Previous Studio cache"
        let storedReport = ApplicationInspectionReport(application: original, locations: [
            .init(path: original.path, role: "application", state: "measured", bytes: 4096, alloc: 4096),
            .init(path: oldCache, relation: "identifier", role: "data", state: "measured", bytes: 8192, alloc: 8192)
        ], complete: true, catalogueRevision: "old-catalogue")
        let transport = ReviewFixtureTransport.shared
        let token = "app-identity-catalogue-" + UUID().uuidString
        await transport.register(token, reviews: [])
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config)
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        let store = EbbStore()
        store.connection = .ready(client)
        store.engineCapabilities = ["direct-app-inspection-v1"]
        store.section = .apps
        store.appsState.replaceCatalogue(.init(apps: [original], complete: true, revision: "old-catalogue"))
        let inspection = store.appInspection
        let previous = AppInspectionFixtureClient(report: storedReport)
        let completed = expectation(description: "Initial inspection is verified")
        let oldObservation = inspection.$phase.sink { if $0.ready != nil { completed.fulfill() } }
        inspection.inspect(original, client: previous, paths: [])
        await fulfillment(of: [completed], timeout: 2)
        oldObservation.cancel()
        let priorID = try XCTUnwrap(inspection.phase.ready?.id)
        inspection.selected = [oldCache]
        await transport.respondWith(token, method: "POST", path: "/apps/catalogue",
            data: try JSONEncoder().encode(ApplicationCatalogue(apps: [replacement], complete: true, revision: "new-catalogue")))
        await transport.respondWith(token, method: "POST", path: "/apps/inspections", status: 503,
            data: Data(#"{"error":"Fixture stops after recording the new check"}"#.utf8))
        let gate = await transport.hold(token, endpoint: "inspections")
        addTeardownBlock { await gate.release(); await store.stop(); session.invalidateAndCancel(); await transport.unregister(token) }

        await store.load(force: true)
        XCTAssertEqual(store.appsState.entry(at: replacement.path), .live(replacement))
        XCTAssertNil(inspection.phase.displayed, "The old file list belongs to a different app.")
        XCTAssertNil(inspection.phase.ready)
        XCTAssertTrue(inspection.selected.isEmpty)
        let oldReview = PlanRequest(app: replacement.path, appPaths: [oldCache], appInspection: priorID, source: "native-apps")
        XCTAssertFalse(store.ownsAppReview(oldReview, entry: .live(replacement)))
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
            let (host, window) = AppLibraryFixture.mount(
                LiveInstalledAppDetail(store: store, activity: AppActivity(runningPaths: []), app: replacement)
                    .environment(\.colorScheme, scheme).background(EbbTheme.paper),
                size: CGSize(width: 740, height: 540), appearance: NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            XCTAssertNil(outline(in: host))
            let labels = ["Render Studio", "Checking this app", "Ready to review"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            XCTAssertNotNil(frames[labels[0]])
            XCTAssertNotNil(frames[labels[1]])
            XCTAssertNil(frames[labels[2]])
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
                    to: URL(fileURLWithPath: directory).appendingPathComponent("app-identity-reload-\(appearance).png"))
            }
        }
        let deadline = ContinuousClock.now + .seconds(2)
        var outgoing: RecordedFixtureRequest?
        repeat {
            outgoing = await transport.requests(token).first { $0.method == "POST" && $0.path.hasSuffix("/apps/inspections") }
            if outgoing != nil { break }
            try await Task.sleep(for: .milliseconds(10))
        } while ContinuousClock.now < deadline
        let request = try JSONDecoder().decode(ApplicationInspectionRequest.self, from: try XCTUnwrap(outgoing).body)
        XCTAssertEqual(request.path, replacement.path)
        let newReport = ApplicationInspectionReport(application: replacement, locations: [
            .init(path: replacement.path, role: "application", state: "measured", bytes: 1024, alloc: 1024)
        ], complete: true, catalogueRevision: "new-catalogue")
        let ready = expectation(description: "The replacement completes its own check")
        let newObservation = inspection.$phase.sink {
            if $0.ready?.report.application == replacement { ready.fulfill() }
        }
        await transport.respondWith(token, method: "POST", path: "/apps/inspections", data: try JSONEncoder().encode(
            ApplicationInspection(id: request.id, path: replacement.path, state: "ready", created: Date().ISO8601Format(),
                expires: Date().addingTimeInterval(300).ISO8601Format(), report: newReport)))
        await store.load(force: true)
        await gate.release()
        await fulfillment(of: [ready], timeout: 2)
        newObservation.cancel()
        let requests = await transport.requests(token).filter { $0.method == "POST" && $0.path.hasSuffix("/apps/inspections") }
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(inspection.phase.ready?.inventory.removablePaths, [replacement.path])
        XCTAssertTrue(inspection.selected.isEmpty)
    }

    func testEarlierResultsBelongToOneAppRevisionScopeAndService() async throws {
        let app = ApplicationMetadata(name: self.app.name, bundleId: self.app.bundleId, path: self.app.path, metadataRevision: "fixture-a")
        let replacement = ApplicationMetadata(name: app.name, bundleId: app.bundleId, path: app.path, metadataRevision: "fixture-b")
        let report = ApplicationInspectionReport(application: app, locations: [
            .init(path: app.path, role: "application", state: "measured", bytes: 4096, alloc: 4096)
        ], complete: true)
        for scope in ["metadata", "additional paths", "service", "catalogue", "recheck", "file operation"] {
            let state = AppInspectionState()
            let client = AppInspectionFixtureClient(report: report)
            let ready = expectation(description: scope)
            let observer = state.$phase.sink { if $0.ready != nil { ready.fulfill() } }
            state.inspect(app, client: client, paths: [])
            await fulfillment(of: [ready], timeout: 3)
            observer.cancel()
            if scope == "recheck" { state.needsRecheck(id: try XCTUnwrap(state.phase.ready).id) }
            await state.stop()
            if scope == "catalogue" {
                state.reconcileCatalogue(.init(apps: [replacement], complete: true), previous: nil)
            }
            if scope == "file operation" { await state.invalidateFileReports() }
            let owner = scope == "service" ? AppInspectionFixtureClient(report: report) : client
            let selection = scope == "metadata" ? replacement : app
            let paths = scope == "additional paths" ? ["/Applications/Local archive"] : []
            state.inspect(selection, client: owner, paths: paths)
            XCTAssertNil(state.phase.displayed, scope)
            XCTAssertNil(state.phase.ready, scope)
            await state.stop(discardingHistory: true)
        }
    }

    func testOlderReportInventoryIsReleasedAfterThreeMoreChecksAndOnReset() async throws {
        let state = AppInspectionState()
        let client = AppInspectionFixtureClient()
        addTeardownBlock { await state.stop(discardingHistory: true) }
        weak var oldest: AppFileNode?
        weak var second: AppFileNode?
        for index in 0..<4 {
            let app = ApplicationMetadata(name: "Studio \(index)", bundleId: "com.example.studio\(index)",
                path: "/Applications/Studio \(index).app", metadataRevision: "fixture-\(index)")
            await client.setReport(.init(application: app, locations: [
                .init(path: app.path, role: "application", state: "measured", bytes: 4096, alloc: 4096, observationRevision: "bundle")
            ], complete: true))
            let ready = expectation(description: app.path)
            let observer = state.$phase.sink { if $0.ready?.report.application == app { ready.fulfill() } }
            state.inspect(app, client: client, paths: [])
            await fulfillment(of: [ready], timeout: 3)
            observer.cancel()
            if index == 0 { oldest = state.phase.ready?.inventory.roots.first }
            if index == 1 {
                second = state.phase.ready?.inventory.roots.first
                XCTAssertNotNil(oldest)
            }
        }
        XCTAssertNil(oldest)
        XCTAssertNotNil(second)
        await state.stop(discardingHistory: true)
        XCTAssertNil(second)
    }

    func testRecheckRestoresOnlySelectionsWithUnchangedObservations() async throws {
        let store = EbbStore()
        let state = store.appInspection
        let cache = "/Users/sample/Library/Caches/com.example.Studio"
        let preferences = "/Users/sample/Library/Preferences/com.example.Studio.plist"
        let support = "/Users/sample/Library/Application Support/com.example.Studio"
        let legacy = "/Users/sample/Library/Logs/com.example.Studio"
        let missing = "/Users/sample/Library/Saved Application State/com.example.Studio.savedState"
        let shared = "/Users/sample/Library/Preferences/ByHost/com.example.Studio.plist"
        let bundle = ApplicationInspectionLocation(path: app.path, role: "application", state: "measured",
                                                   bytes: 4096, alloc: 4096, observationRevision: "bundle")
        func item(_ path: String, revision: String?, relation: String = "identifier") -> ApplicationInspectionLocation {
            .init(path: path, relation: relation, role: "data", state: "measured",
                  bytes: 1024, alloc: 4096, observationRevision: revision)
        }
        let stable = item(cache, revision: "cache")
        let legacyItem = item(legacy, revision: nil)
        let client = AppInspectionFixtureClient(report: .init(application: app, locations: [
            bundle, stable, item(preferences, revision: "old"), item(support, revision: "support"), legacyItem,
            item(missing, revision: "old-state"), item(shared, revision: "old-prefs")
        ], complete: true))
        func recheck(_ name: String) async {
            state.inspect(app, client: client, paths: [])
            let ready = expectation(description: name)
            let observation = state.$phase.sink { if $0.ready != nil { ready.fulfill() } }
            await fulfillment(of: [ready], timeout: 2)
            observation.cancel()
        }

        await recheck("First observation")
        let earlierChoices: Set<String> = [cache, preferences, support, legacy, missing, shared]
        XCTAssertEqual(state.phase.ready?.inventory.removablePaths, earlierChoices.union([app.path]))
        state.selected = earlierChoices
        let (host, window) = AppLibraryFixture.mount(
            LiveInstalledAppDetail(store: store, activity: AppActivity(runningPaths: []), app: app)
                .background(EbbTheme.paper), size: CGSize(width: 610, height: 540))
        defer { window.contentView = nil }
        let table = try XCTUnwrap(outline(in: host))
        let viewport = try XCTUnwrap(table.enclosingScrollView)
        let frame = viewport.convert(viewport.bounds, to: host)
        let keepReason = "Another installed copy uses this location."
        let updated = [bundle, stable, item(preferences, revision: "new"),
                       item(support, revision: "support", relation: "documented"), legacyItem,
                       .init(path: shared, shared: true, keptBecause: keepReason, role: "data", state: "kept")]
        await client.setReport(.init(application: app, locations: updated, complete: true))
        await recheck("Same application, changed observations")
        XCTAssertEqual(state.selected, [cache])
        let checked = try XCTUnwrap(state.phase.ready)
        XCTAssertEqual(checked.selectionChangeNotice, "5 earlier selections cleared")
        XCTAssertEqual(checked.clearedSelections.map(\.path), [preferences, support, legacy, missing, shared].sorted())
        let reasons = Dictionary(uniqueKeysWithValues: checked.clearedSelections.map { ($0.path, $0.reason) })
        XCTAssertEqual(reasons[preferences], "The file or its recorded relationship to the app changed.")
        XCTAssertEqual(reasons[support], reasons[preferences])
        XCTAssertEqual(reasons[legacy], "The two checks could not verify that this is the same file.")
        XCTAssertEqual(reasons[missing], "The latest check did not list this location.")
        XCTAssertEqual(reasons[shared], keepReason)
        XCTAssertEqual(state.phase.ready?.inventory.removablePaths, [app.path, cache, preferences, support, legacy])
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(outline(in: host) === table)
        XCTAssertEqual(viewport.convert(viewport.bounds, to: host), frame)
        let labels = ["5 earlier selections cleared", "Last check", "1 selected"]
        let rendered = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertNotNil(rendered[label], label) }

        let updatedApp = ApplicationMetadata(name: app.name, bundleId: app.bundleId, path: app.path,
                                             systemProtected: false, metadataRevision: String(repeating: "a", count: 64))
        await client.setReport(.init(application: updatedApp, locations: updated, complete: true))
        await recheck("Changed application with identical locations")
        XCTAssertTrue(state.selected.isEmpty)
        XCTAssertEqual(state.phase.ready?.selectionChangeNotice, "1 earlier selection cleared")
        XCTAssertEqual(state.phase.ready?.clearedSelections.map(\.path), [cache])
        XCTAssertEqual(state.phase.ready?.clearedSelections.first?.reason,
                       "The app’s recorded details changed. Choose this file again if you want to include it.")
        await store.stop()
    }

    func testChangedReviewKeepsDraftThroughFailedRecheckAndRecovery() async throws {
        let longApp = ApplicationMetadata(name: "Archive Studio — Customer Research and Production 東京", bundleId: "com.example.Studio", path: app.path)
        let cache = "/Users/sample/Library/Caches/com.example.Studio"
        let report = ApplicationInspectionReport(application: longApp, locations: [
            .init(path: app.path, role: "application", state: "measured", bytes: 4096, alloc: 4096),
            .init(path: cache, relation: "identifier", role: "data", state: "measured", bytes: 0, alloc: 0, observationRevision: "cache"),
            .init(path: "/Users/sample/Library/Preferences/com.example.Studio.plist", relation: "identifier", role: "data", state: "measured", bytes: 512, alloc: 4096),
            .init(path: "/Users/sample/Library/Group Containers/group.com.example.Studio", shared: true, role: "data", state: "kept"),
            .init(path: "/Users/sample/Library/Application Support/Studio", role: "data", state: "unavailable")
        ], complete: false, issues: [.init(path: "/Users/sample/Library", message: "Some locations could not be read.")])
        let transport = ReviewFixtureTransport.shared
        let token = "app-recheck-" + UUID().uuidString
        await transport.register(token, reviews: [])
        await transport.respondWith(token, path: "/health", data: try JSONEncoder().encode(Health(ok: true, version: "0.8.210", allowed: true, capabilities: ["selective-app-removal-v1"])))
        await transport.respondWith(token, method: "POST", path: "/plans", status: 409,
                                    data: Data(#"{"error":"App files changed","code":"app-inspection-changed"}"#.utf8))
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let store = EbbStore()
        store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session))
        let state = store.appInspection
        let fixture = AppInspectionFixtureClient(report: report)
        let first = expectation(description: "First inspection")
        let initially = state.$phase.sink { if $0.ready != nil { first.fulfill() } }
        state.inspect(longApp, client: fixture, paths: [])
        await fulfillment(of: [first], timeout: 2)
        initially.cancel()
        let ready = try XCTUnwrap(state.phase.ready)
        state.selected = [cache]

        let (host, window) = AppLibraryFixture.mount(
            LiveInstalledAppDetail(store: store, activity: AppActivity(runningPaths: []), app: longApp)
                .background(EbbTheme.paper).environment(\.colorScheme, .dark), size: CGSize(width: 610, height: 540))
        defer { window.contentView = nil }
        window.appearance = NSAppearance(named: .darkAqua)
        let table = try XCTUnwrap(outline(in: host))
        let scroll = try XCTUnwrap(table.enclosingScrollView)
        let frame = scroll.convert(scroll.bounds, to: host)
        let footer = CGRect(x: 0, y: host.isFlipped ? 452 : 0, width: 610, height: 88)
        let labels = ["1 selected", "2 protected", "Partial check", "Review data"]
        let visible = try RenderedViewText.frames(in: host, labels: labels, region: footer)
        for label in labels { XCTAssertNotNil(visible[label], label) }

        // A separate reset plan can be refused without replacing this edit.
        XCTAssertNotEqual(ready.inventory.resetPaths, state.selected)
        await store.plan(.init(app: longApp.path, appPaths: ready.inventory.resetPaths.sorted(), appInspection: ready.id, source: "native-app-reset"))
        XCTAssertNil(store.reviewPlan)
        XCTAssertNil(state.phase.ready)
        XCTAssertEqual(state.selected, [cache])
        let writes = await transport.writes(token)
        XCTAssertEqual(writes, ["plans"])

        await fixture.setStartFailure("The app’s original location is offline.")
        let failed = expectation(description: "Failed refresh retains the old result")
        let failure = state.$phase.sink { if case .refreshFailed = $0 { failed.fulfill() } }
        state.inspect(longApp, client: fixture, paths: [])
        await fulfillment(of: [failed], timeout: 2)
        failure.cancel()
        host.layoutSubtreeIfNeeded()
        XCTAssertNil(state.phase.ready)
        XCTAssertEqual(state.phase.displayed?.id, ready.id)
        XCTAssertEqual(state.selected, [cache])
        XCTAssertTrue(outline(in: host) === table)
        XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frame)
        XCTAssertFalse(try XCTUnwrap(table.dataSource as? AppFilesOutlineCoordinator).selectionEnabled)
        let failureLabels = ["Check failed", "Previous selection", "2 protected", "Partial check", "Details"]
        let failedText = try RenderedViewText.frames(in: host, labels: failureLabels)
        for label in failureLabels { XCTAssertNotNil(failedText[label], label) }

        await fixture.setStartFailure(nil)
        let retried = expectation(description: "New inspection recovers")
        let recovered = state.$phase.sink { if $0.ready != nil { retried.fulfill() } }
        state.inspect(longApp, client: fixture, paths: [])
        await fulfillment(of: [retried], timeout: 2)
        recovered.cancel()
        host.layoutSubtreeIfNeeded()
        XCTAssertNotEqual(state.phase.ready?.id, ready.id)
        XCTAssertEqual(state.selected, [cache])
        XCTAssertTrue(outline(in: host) === table)
        XCTAssertTrue(try XCTUnwrap(table.dataSource as? AppFilesOutlineCoordinator).selectionEnabled)
        await store.stop()
        await transport.unregister(token)
    }

    func testOwnedTaskDoesNotRetainInspectorAndLateResponseReleasesContext() async {
        let client = AppInspectionFixtureClient(holdFirstStart: true)
        var state: AppInspectionState? = AppInspectionState()
        weak var weakState = state
        state?.inspect(app, client: client, paths: [])
        await client.waitForStarts(1)
        state = nil
        XCTAssertNil(weakState)
        await client.releaseStart()
        await client.waitForCancellations(1)
    }

    func testLiveExportOmitsUnknownSizesAndPreservesFormulaEscaping() throws {
        let metadata = ApplicationMetadata(name: "=formula()", bundleId: "com.example.app", path: app.path, systemProtected: false)
        let catalogue = ApplicationCatalogue(apps: [metadata], complete: false, issues: [ApplicationCatalogueIssue(path: "/Applications", message: "One location was unreadable")])
        let json = try LiveAppInventoryEncoding.data(catalogue: catalogue, inspection: nil, format: .json)
        let text = try XCTUnwrap(String(data: json, encoding: .utf8))
        XCTAssertFalse(text.contains("\"bytes\"")); XCTAssertTrue(text.contains("unreadable"))
        let csv = try XCTUnwrap(String(data: LiveAppInventoryEncoding.data(catalogue: catalogue, inspection: nil, format: .csv), encoding: .utf8))
        XCTAssertTrue(csv.contains("\t=formula()")); XCTAssertTrue(csv.contains("\"\",\"\",\"false\""))
    }

    func testSearchKeepsTheInspectedApplicationAndDiskSizeInventoryRemainsAvailable() {
        let suite = UserDefaults(suiteName: "live-app-source-" + UUID().uuidString)!
        let state = InstalledAppsState(preferences: suite)
        let scanned = InstalledApp(name: app.name, bundleId: app.bundleId, path: app.path, bytes: 1024, alloc: 1024, apple: false, rootOwned: false, executable: "Studio")
        state.replaceInventory([scanned]); state.replaceCatalogue(ApplicationCatalogue(apps: [app], complete: true))
        state.filter = "No matching app"
        XCTAssertTrue(state.listing.entries.isEmpty); XCTAssertEqual(state.entry(at: state.selectedPath)?.path, app.path)
        state.filter = ""; state.showsDiskScan = true
        XCTAssertEqual(state.listing.apps, [scanned]); XCTAssertEqual(state.listing.entries.first?.measuredBytes, 1024)
        state.showsDiskScan = false
        XCTAssertEqual(state.listing.entries.first?.path, app.path); XCTAssertNil(state.listing.entries.first?.measuredBytes)
    }

    func testSwitchingToDiskInventoryKeepsTheExactOpenAppAndItsOwnDraftOutsideSearch() async throws {
        let token = "app-scan-source-" + UUID().uuidString
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config); defer { session.invalidateAndCancel() }
        let preferences = try XCTUnwrap(UserDefaults(suiteName: "ebb.app-selection-test.\(UUID().uuidString)"))
        let state = InstalledAppsState(preferences: preferences)
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        let store = EbbStore(appsState: state); store.connection = .ready(client); store.section = .apps
        store.engineCapabilities = ["direct-app-inspection-v1", "selective-app-removal-v1"]
        store.status = Status(version: "0.8.342", scan: .init(running: false), last: .init(id: "scan", time: Date().ISO8601Format(), root: "/SampleDisk"), defaultRoot: "/SampleDisk", fullDiskAccess: true, access: .init(kind: "app"), askAvailable: false, sandboxed: true)
        let other = ApplicationMetadata(name: "Browser", bundleId: "com.example.Browser", path: "/Applications/Browser.app")
        let scannedApp = InstalledApp(name: app.name, bundleId: app.bundleId, path: app.path, bytes: 1024, alloc: 1024, apple: false, rootOwned: false, executable: "Studio")
        let scannedOther = InstalledApp(name: other.name, bundleId: other.bundleId, path: other.path, bytes: 4096, alloc: 4096, apple: false, rootOwned: false, executable: "Browser")
        state.replaceCatalogue(.init(apps: [other, app], complete: true))
        state.selectedPath = app.path
        state.filter = "Browser"
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        await ReviewFixtureTransport.shared.respondWith(token, path: "/apps", data: try JSONEncoder().encode(AppsResponse(apps: [scannedOther, scannedApp])))

        await store.showScannedAppInventory()

        XCTAssertTrue(state.showsDiskScan)
        XCTAssertEqual(state.listing.paths, [other.path])
        XCTAssertEqual(state.selectedPath, app.path)
        XCTAssertEqual(state.entry(at: state.selectedPath), .scanned(scannedApp))
        state.rememberRemovalChoice([], for: app.path)
        state.showsDiskScan = false
        state.replaceCatalogue(.init(apps: [other], complete: true))
        XCTAssertEqual(state.removalChoice(for: app.path), [])
        state.replaceInventory([scannedOther])
        XCTAssertNil(state.removalChoice(for: app.path))
        await store.stop()
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testChoosingAnUnavailableAppDoesNotRestartThePreviouslyOpenCheck() throws {
        let store = EbbStore()
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config); defer { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: "unavailable-app", session: session)
        store.connection = .ready(client)
        store.section = .apps
        store.engineCapabilities = ["direct-app-inspection-v1"]
        store.appsState.replaceCatalogue(.init(apps: [app], complete: true))
        store.appsState.selectedPath = app.path
        store.appsState.pendingURL = URL(fileURLWithPath: "/Applications/Missing.app")

        store.resolvePendingApplication()

        XCTAssertNil(store.appsState.pendingURL)
        XCTAssertEqual(store.appsState.selectedPath, app.path)
        XCTAssertNil(store.appInspection.phase.path)
        XCTAssertNotNil(store.error)
    }

    func testInstallerIntakeDoesNotOpenAReplacementFromTheFreshCatalogue() {
        let store = EbbStore()
        store.section = .apps
        store.engineCapabilities = ["direct-app-inspection-v1"]
        let path = "/opt/Vendor/Suggested.app"
        let suggestion = ApplicationMetadata(name: "Suggested", bundleId: "com.example.original", version: "1.0.0",
            path: path, executable: "Main")
        let replacement = ApplicationMetadata(name: "Replacement", bundleId: "com.example.replacement", version: "1.0.0",
            path: path, executable: "Main")
        store.appsState.replaceCatalogue(.init(apps: [app, replacement], complete: true))
        store.appsState.selectedPath = app.path
        store.appsState.pendingURL = URL(fileURLWithPath: path)
        store.appsState.pendingInstallerIdentity = suggestion

        store.resolvePendingApplication()

        XCTAssertNil(store.appsState.pendingURL)
        XCTAssertNil(store.appsState.pendingInstallerIdentity)
        XCTAssertEqual(store.appsState.selectedPath, app.path)
        XCTAssertNil(store.appInspection.phase.path)
        XCTAssertNil(store.reviewPlan)
        XCTAssertTrue(store.error?.contains("changed") == true)
    }

    func testInstallerIntakeSendsOutsideCopiesToTheCatalogueAndFileCheck() async throws {
        let selected = ApplicationMetadata(name: "Studio", bundleId: "com.example.studio", path: "/opt/vendor/Studio.app")
        let sibling = ApplicationMetadata(name: "Studio Beta", bundleId: "com.example.Studio", path: "/usr/local/beta/Studio Beta.app")
        let unrelated = ApplicationMetadata(name: "Viewer", bundleId: "com.example.viewer", path: "/opt/viewer/Viewer.app")
        let report = ApplicationInstallerDiscoveryResult(apps: [selected, sibling, unrelated], checkedReceipts: 3,
            totalReceipts: 4, uncheckedPaths: 0, checkedAt: Date(), isComplete: false)
        let transport = ReviewFixtureTransport.shared
        let token = "installer-peers-" + UUID().uuidString
        await transport.register(token, reviews: [])
        let catalogue = ApplicationCatalogue(apps: [selected, sibling], complete: true)
        await transport.respondWith(token, method: "POST", path: "/apps/catalogue", data: try JSONEncoder().encode(catalogue))
        await transport.respondWith(token, method: "POST", path: "/apps/inspections", status: 503,
            data: Data(#"{"error":"Fixture stops after capturing the inspection request"}"#.utf8))
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ReviewURLProtocol.self]
        let connection = URLSession(configuration: config)
        defer { connection.invalidateAndCancel() }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: connection)
        let store = EbbStore()
        store.connection = .ready(client)
        store.engineCapabilities = ["direct-app-inspection-v1"]
        store.status = Status(version: "0.8.365", scan: .init(running: false), defaultRoot: "/", fullDiskAccess: true,
            access: .init(kind: "app"), askAvailable: false, sandboxed: false)
        await store.appsState.installerDiscovery.read(force: false) { _ in report }
        let submitted = expectation(description: "Fixture receives the combined inspection")
        let observer = store.appInspection.$phase.sink { if case .failed = $0 { submitted.fulfill() } }
        XCTAssertTrue(store.openInstallerApplication(selected))
        await fulfillment(of: [submitted], timeout: 3)
        observer.cancel()

        let requests = await transport.requests(token)
        let loaded = try XCTUnwrap(requests.first { $0.path.hasSuffix("/apps/catalogue") })
        let inspected = try XCTUnwrap(requests.first { $0.path.hasSuffix("/apps/inspections") && $0.method == "POST" })
        let expected = [selected.path, sibling.path]
        XCTAssertEqual(try JSONDecoder().decode(ApplicationCatalogueRequest.self, from: loaded.body).paths, expected)
        let inspection = try JSONDecoder().decode(ApplicationInspectionRequest.self, from: inspected.body)
        XCTAssertEqual(inspection.path, selected.path)
        XCTAssertEqual(inspection.paths, expected)
        XCTAssertEqual(store.appsState.selectedPath, selected.path)
        XCTAssertNil(store.reviewPlan)
        await store.stop()
        await transport.unregister(token)
    }

    func testSwitchingTheOpenAppRetiresItsReviewDuringBothServiceReads() async throws {
        let transport = ReviewFixtureTransport.shared
        let next = ApplicationMetadata(name: "Other Studio", bundleId: "com.example.Other", path: "/Applications/Other Studio.app")
        for (endpoint, status) in [("health", 200), ("plans", 200), ("plans", 503)] {
            let token = "app-review-owner-" + UUID().uuidString
            await transport.register(token, reviews: [])
            try await transport.respondWith(token, path: "/health", data: JSONEncoder().encode(
                Health(ok: true, version: "0.8.222", allowed: true, capabilities: ["selective-app-removal-v1"])))
            let prepared = Plan(id: "owned-app-review", created: "2026-11-25T00:00:00Z", expires: "2100-01-01T00:00:00Z",
                source: "native-apps", items: [], bytes: 0, needsApproval: true)
            let response = status == 200 ? try JSONEncoder().encode(prepared) : Data(#"{"error":"The earlier app could not be read"}"#.utf8)
            await transport.respondWith(token, method: "POST", path: "/plans", status: status, data: response)
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [ReviewURLProtocol.self]
            let session = URLSession(configuration: configuration)
            defer { session.invalidateAndCancel() }
            let store = EbbStore()
            store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session))
            store.section = .apps
            store.appsState.replaceCatalogue(ApplicationCatalogue(apps: [app, next], complete: true))
            store.appsState.selectedPath = app.path
            let ready = expectation(description: "Inspection for \(endpoint)")
            let observer = store.appInspection.$phase.sink { if $0.ready != nil { ready.fulfill() } }
            store.appInspection.inspect(app, client: AppInspectionFixtureClient(), paths: [])
            await fulfillment(of: [ready], timeout: 2)
            observer.cancel()
            let id = try XCTUnwrap(store.appInspection.phase.ready).id
            let gate = await transport.hold(token, endpoint: endpoint)
            let request = PlanRequest(app: app.path, appPaths: [app.path], appInspection: id, source: "native-apps")
            let review = Task { await store.plan(request, appEntry: .live(app)) }
            await gate.waitUntilHeld()
            store.appsState.selectedPath = next.path
            await gate.release()
            await review.value

            XCTAssertNil(store.reviewPlan)
            XCTAssertTrue(store.reviews.isEmpty)
            XCTAssertNil(store.error)
            let writes = await transport.requests(token).filter { $0.method == "POST" }.map(\.path)
            let expected = endpoint == "health" ? [] : status == 503 ? ["/api/v1/plans"] : ["/api/v1/plans", "/api/v1/plans/owned-app-review/discard"]
            XCTAssertEqual(writes, expected)
            XCTAssertNil(store.busyAction)
            await store.stop()
            await transport.unregister(token)
        }
    }

    func testLateDiskInventoryCannotOverrideANewerLiveLibraryChoice() async throws {
        let token = "app-source-" + UUID().uuidString
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        await ReviewFixtureTransport.shared.respondWith(token, path: "/apps", data: try JSONEncoder().encode(AppsResponse(apps: [])))
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config); defer { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        let store = EbbStore(); store.connection = .ready(client); store.section = .apps
        store.engineCapabilities = ["direct-app-inspection-v1"]
        store.status = Status(version: "0.8.35", scan: ScanState(running: false), last: Meta(id: "scan", time: Date().ISO8601Format(), root: "/SampleDisk"), defaultRoot: "/SampleDisk", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        store.appsState.replaceCatalogue(ApplicationCatalogue(apps: [app], complete: true))
        let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "apps")
        let task = Task { await store.showScannedAppInventory() }; await gate.waitUntilHeld()
        store.showLiveAppLibrary()
        await gate.release(); await task.value
        XCTAssertFalse(store.appsState.showsDiskScan); XCTAssertEqual(store.appsState.listing.entries.first?.path, app.path)
        await store.stop(); await ReviewFixtureTransport.shared.unregister(token)
    }

    func testLongFailureRetainsNoRemovalAuthorityAndRendersWithBoundedDetails() async throws {
        let message = "A file location couldn’t be checked: " + String(repeating: "Müşteri arşivi/東京/", count: 150)
        let client = AppInspectionFixtureClient(startFailure: message), store = EbbStore()
        let failed = expectation(description: "The failure remains local to this inspector")
        let observation = store.appInspection.$phase.sink { if case .failed = $0 { failed.fulfill() } }
        store.appInspection.inspect(app, client: client, paths: [])
        await fulfillment(of: [failed], timeout: 2)
        XCTAssertNil(store.appInspection.phase.ready); XCTAssertFalse(store.appInspection.isBusy)
        XCTAssertTrue(store.appInspection.selected.isEmpty); XCTAssertNil(store.error)
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let host = NSHostingView(rootView: LiveInstalledAppDetail(store: store, activity: AppActivity(runningPaths: []), app: app).frame(width: 610, height: 540).environment(\.colorScheme, scheme).background(EbbTheme.paper))
            host.frame = CGRect(x: 0, y: 0, width: 610, height: 540)
            let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
            window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: rep)
                try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("live-app-long-failure-\(appearance).png"))
            }
            window.contentView = nil
        }
        observation.cancel(); await store.stop()
    }

    func testReadyAndEarlierChecksKeepTheOutlineFrameAtNativeWorkspaceWidths() async throws {
        let client = AppInspectionFixtureClient(), store = EbbStore()
        store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: "layout-fixture"))
        let ready = expectation(description: "Inspection ready for component rendering")
        let observation = store.appInspection.$phase.sink { if $0.ready != nil { ready.fulfill() } }
        store.appInspection.inspect(app, client: client, paths: [])
        await fulfillment(of: [ready], timeout: 2); observation.cancel()
        let activity = AppActivity(runningPaths: [])
        let reviewed = try XCTUnwrap(store.appInspection.phase.ready).report.application
        store.appsState.replaceCatalogue(ApplicationCatalogue(apps: [reviewed], complete: true))
        store.appsState.selectApp(reviewed.path)
        store.engineCapabilities = ["direct-app-inspection-v1"]
        var frames: [String: CGRect] = [:]
        var stopping: Task<Void, Never>?
        for state in ["ready", "expired", "refreshing", "stopping", "stopped"] {
            if state == "expired" { store.appInspection.needsRecheck(id: try XCTUnwrap(store.appInspection.phase.ready).id) }
            if state == "refreshing" { await client.holdNextWaits(); store.appInspection.inspect(app, client: client, paths: []) }
            if state == "stopping" {
                await client.waitForStarts(2)
                await client.holdCancellation(refusing: false)
                stopping = try XCTUnwrap(store.appInspection.stopCheck())
                await client.waitForCancellations(2)
            }
            if state == "stopped" { await client.releaseCancellation(); await stopping?.value }
            for width in [CGFloat(610), 781] {
                for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                    let host = NSHostingView(rootView: LiveInstalledAppDetail(store: store, activity: activity, app: reviewed).frame(width: width, height: 540).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                    host.frame = CGRect(x: 0, y: 0, width: width, height: 540)
                    let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                    window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
                    window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                    let table = try XCTUnwrap(outline(in: host)), scroll = try XCTUnwrap(table.enclosingScrollView)
                    let key = "\(width)-\(appearance)", frame = scroll.convert(scroll.bounds, to: host)
                    if state == "ready" { frames[key] = frame } else { XCTAssertEqual(frame, frames[key]) }
                    XCTAssertGreaterThanOrEqual(frame.height, 4 * table.rowHeight, "The file viewport must have room for four rows")
                    let coordinator = try XCTUnwrap(table.dataSource as? AppFilesOutlineCoordinator)
                    XCTAssertEqual(coordinator.selectionEnabled, state == "ready")
                    let first = try XCTUnwrap(table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? AppFileNameCell)
                    XCTAssertEqual(first.check.state, .on, "Previous selection stays visible during refresh and expiry")
                    XCTAssertEqual(first.check.isEnabled, state == "ready", "Old results cannot change the removal selection")
                    if width == 610, appearance == "dark" {
                        let headings = ["ready": "Ready to review", "expired": "Earlier results", "refreshing": "Checking app and related files",
                                        "stopping": "Stopping check", "stopped": "Check stopped"]
                        let heading = try XCTUnwrap(headings[state])
                        let action = ["refreshing", "stopping"].contains(state) ? "Stop" : "Check again"
                        var labels = [action, "App details", "Review removal"]
                        if state == "stopping" {
                            // The changing spinner frame can affect recognition of an unchanged title in the full render.
                            let title = CGRect(x: 44, y: host.isFlipped ? 119 : host.bounds.height - 144, width: 240, height: 25)
                            XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: [heading], region: title)[heading])
                        } else {
                            labels.append(heading)
                        }
                        let text = try RenderedViewText.frames(in: host, labels: labels)
                        for label in labels { XCTAssertNotNil(text[label], "\(state): \(label)") }
                    }
                    if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: rep)
                        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("live-app-\(state)-\(Int(width))-\(appearance).png"))
                    }
                    window.contentView = nil
                }
            }
            for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                let host = NSHostingView(rootView: InstalledAppsView(store: store, activity: activity).frame(width: 1112, height: 704).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                host.frame = CGRect(x: 0, y: 0, width: 1112, height: 704)
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
                window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                let table = try XCTUnwrap(outline(in: host)), scroll = try XCTUnwrap(table.enclosingScrollView)
                XCTAssertEqual(scroll.bounds.width, 781 - 2 * StorageWorkspaceLayout.inset, accuracy: 1)
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: rep)
                    try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("live-app-workspace-\(state)-\(appearance).png"))
                }
                window.contentView = nil
            }
        }
        await client.releaseWaits(); await store.stop()
    }

    private func outline(in view: NSView) -> NSOutlineView? {
        if let table = view as? NSOutlineView { return table }
        return view.subviews.lazy.compactMap { self.outline(in: $0) }.first
    }
}
