import AppKit
import Combine
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class RemovedAppsLayoutTests: XCTestCase {
    func testReadyAndRefreshingKeepNativeOutlineAndScrollbarGeometryAtBothWidths() async throws {
        let (store, backend, feed, inspector) = try await fixture()
        addTeardownBlock { await backend.releaseAll(); await inspector.releaseWaits(); await store.stop(); feed.continuation.finish() }
        let entry = try XCTUnwrap(store.removedApps.selected)
        let state = store.appInspection
        let earlier = try XCTUnwrap(state.phase.ready?.inventory.removablePaths.first)
        state.selected = [earlier]
        var frames: [String: CGRect] = [:]
        for phase in ["ready", "refreshing", "rechecked"] {
            if phase == "refreshing" {
                await inspector.holdNextWaits()
                state.inspect(entry.application, presence: try XCTUnwrap(store.removedApps.selection), client: inspector)
            } else if phase == "rechecked" {
                let ready = expectation(description: "Earlier app checked again")
                let observation = state.$phase.sink { if $0.ready != nil { ready.fulfill() } }
                await inspector.releaseWaits()
                await fulfillment(of: [ready], timeout: 2)
                observation.cancel()
                XCTAssertTrue(state.selected.isEmpty)
            }
            for width in [CGFloat(569), 781] {
                for dark in [false, true] {
                    let key = "\(Int(width))-\(dark)", label = "left-behind-\(phase)-\(Int(width))-\(dark ? "dark" : "light")"
                    try render(RemovedAppDetail(store: store, entry: entry), width: width, height: 540, dark: dark, name: label) { host in
                        let outline = try XCTUnwrap(self.outline(in: host)), scroll = try XCTUnwrap(outline.enclosingScrollView)
                        let frame = scroll.convert(scroll.bounds, to: host)
                        if phase == "ready" { frames[key] = frame } else { XCTAssertEqual(frame, frames[key]) }
                        XCTAssertGreaterThan(outline.visibleRect.height, 116)
                        XCTAssertEqual(scroll.scrollerStyle, .overlay)
                        XCTAssertEqual(scroll.verticalScroller?.controlSize, .small)
                        let timestamp = phase == "refreshing" ? "Earlier check" : "Last check"
                        let timeLabels = try RenderedViewText.frames(in: host, labels: [timestamp, "Choose files"])
                        XCTAssertNotNil(timeLabels["Choose files"], label)
                        XCTAssertTrue(host.bounds.contains(try XCTUnwrap(timeLabels[timestamp], label)))
                        if phase == "rechecked" {
                            let notice = "1 earlier selection cleared"
                            let rendered = try RenderedViewText.frames(in: host, labels: [notice])
                            XCTAssertNotNil(rendered[notice], label)
                        }
                        let actions = ["Earlier location", "App details", "Helpers", "Forget this app"]
                        let labels = try RenderedViewText.frames(in: host, labels: actions, region: CGRect(x: 0, y: host.isFlipped ? 90 : host.bounds.height - 145, width: width, height: 55))
                        let bounds = try actions.map { try XCTUnwrap(labels[$0], "Missing header action: \($0), \(label)") }
                        for frame in bounds { XCTAssertTrue(host.bounds.contains(frame)) }
                        for index in 1..<bounds.count {
                            XCTAssertGreaterThan(bounds[index].minX, bounds[index - 1].maxX - 0.25)
                            XCTAssertEqual(bounds[index].midY, bounds[0].midY, accuracy: 4)
                        }
                    }
                }
            }
        }
        await inspector.releaseWaits(); await store.stop()
    }

    func testWorkspaceAndDetailsStayReadableWithLongNamesAndNoNestedListBackgrounds() async throws {
        let (store, backend, feed, inspector) = try await fixture()
        addTeardownBlock { await backend.releaseAll(); await inspector.releaseWaits(); await store.stop(); feed.continuation.finish() }
        for dark in [false, true] {
            for width in [CGFloat(900), 1112] {
                try render(InstalledAppsView(store: store, activity: AppActivity(runningPaths: [])), width: width, height: 704, dark: dark, name: "left-behind-workspace-\(Int(width))-\(dark ? "dark" : "light")") { host in
                    XCTAssertNotNil(self.outline(in: host))
                    let date = try XCTUnwrap(store.appInspection.phase.ready?.receivedAt)
                    let time = date.formatted(date: .omitted, time: .shortened)
                    let stamp = try RenderedViewText.frames(in: host, labels: [time], retryMissing: true)
                    XCTAssertNotNil(stamp[time], "Check time clipped at width \(width)")
                    let tables = self.tables(in: host)
                    XCTAssertTrue(tables.contains { $0.accessibilityLabel() == "Applications with files to review" })
                }
            }
            try render(RemovedAppsStatusPopover(state: store.removedApps), width: 430, height: 430, dark: dark, name: "left-behind-details-\(dark ? "dark" : "light")") { _ in }
            try render(RemovedAppIdentityPopover(entry: try XCTUnwrap(store.removedApps.selected)), width: 420, height: 350, dark: dark, name: "left-behind-identity-\(dark ? "dark" : "light")") { _ in }
        }
        XCTAssertTrue(store.appInspection.selected.isEmpty)
        await store.stop()
    }

    func testWelcomeAndUnavailableStatesRetainAppFeaturesAndUseAvailableNativeSymbols() throws {
        for symbol in ["app.dashed", "app.badge", "eye", "exclamationmark.circle"] { XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil)) }
        let store = EbbStore(); store.appsState.page = .leftovers
        for supported in [false, true] {
            store.engineCapabilities = supported ? ["direct-app-inspection-v1", "app-observation-review-v1"] : ["direct-app-inspection-v1"]
            for dark in [false, true] {
                try render(InstalledAppsView(store: store, activity: AppActivity(runningPaths: [])), width: 900, height: 704, dark: dark, name: "left-behind-\(supported ? "welcome" : "unsupported")-\(dark ? "dark" : "light")") { host in
                    let labels = ["Watch for leftover files", "Example file review", "App cache", "Shared app data"]
                    let shown = try RenderedViewText.frames(in: host, labels: labels)
                    if supported {
                        for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(shown[label], label))) }
                        XCTAssertLessThan(try XCTUnwrap(shown[labels[0]]).maxX, try XCTUnwrap(shown[labels[1]]).minX)
                    } else {
                        XCTAssertTrue(shown.isEmpty)
                    }
                }
            }
        }
        XCTAssertTrue(AppsPage.allCases.contains(.library)); XCTAssertTrue(AppsPage.allCases.contains(.updates))
    }

    func testBothWatchChoicesFitTheNarrowWelcomeAtTheSameHeight() throws {
        let store = EbbStore()
        store.engineCapabilities = ["app-observation-review-v1"]
        let endpoint = try XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1"))
        store.connection = .ready(try EbbClient(baseURL: endpoint, token: "owned-watch-choice-layout"))
        let sessionChoice = "Watch this session", everyLaunchChoice = "Watch on every launch"
        for dark in [false, true] {
            try render(RemovedAppsView(store: store), width: 569, height: 540, dark: dark, name: "left-behind-watch-choices-\(dark ? "dark" : "light")") { host in
                let labels = try RenderedViewText.frames(in: host, labels: [sessionChoice, everyLaunchChoice])
                let session = try XCTUnwrap(labels[sessionChoice]), everyLaunch = try XCTUnwrap(labels[everyLaunchChoice])
                XCTAssertTrue(host.bounds.contains(session.union(everyLaunch)))
                XCTAssertLessThan(session.maxX, everyLaunch.minX)
                XCTAssertEqual(session.midY, everyLaunch.midY, accuracy: 3)
            }
        }
    }

    func testStartupStatesKeepVisualAnchorsInPlaceAndShowCheckWhenReady() async throws {
        let backend = AppPresenceFixtureClient(holdFirstStart: true), feed = AppLibraryFeedFixture()
        let removed = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [ReviewURLProtocol.self]
        let transport = URLSession(configuration: configuration)
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: "owned-startup-render", session: transport)
        let store = EbbStore(removedApps: removed)
        addTeardownBlock { await backend.releaseAll(); await store.stop(); transport.invalidateAndCancel(); feed.continuation.finish() }
        store.connection = .ready(client); store.engineCapabilities = ["app-observation-review-v1"]
        store.section = .apps; store.appsState.page = .leftovers
        store.busyAction = "Owned foreground task"
        XCTAssertTrue(store.canEnableApplicationObservation)
        for dark in [false, true] {
            try render(InstalledAppsView(store: store, activity: AppActivity(runningPaths: [])), width: 900, height: 704, dark: dark, name: "app-watch-opt-in-while-busy-900-\(dark ? "dark" : "light")") { _ in }
        }
        store.watchesRemovedApps = true
        let waiting = expectation(description: "Native queued state")
        let pending = removed.$phase.sink { if $0 == .waiting { waiting.fulfill() } }
        removed.start(client: backend, paths: [])
        await fulfillment(of: [waiting], timeout: 2); pending.cancel()
        XCTAssertNotNil(NSImage(systemSymbolName: "clock", accessibilityDescription: nil))
        var anchors: [String: CGFloat] = [:]
        for phase in ["waiting", "starting", "watching"] {
            if phase == "starting" {
                let posted = expectation(description: "Native preparing state")
                await backend.expect("start", posted)
                store.busyAction = nil
                await fulfillment(of: [posted], timeout: 2)
                XCTAssertEqual(removed.phase, .starting)
            } else if phase == "watching" {
                let ready = expectation(description: "Native watch ready")
                let accepted = removed.$phase.sink { if $0 == .watching { ready.fulfill() } }
                await backend.releaseStarts(); await fulfillment(of: [ready], timeout: 2); accepted.cancel()
            }
            for dark in [false, true] {
                for width in [CGFloat(900), 1112] {
                    let key = "\(Int(width))-\(dark)"
                    try render(InstalledAppsView(store: store, activity: AppActivity(runningPaths: [])), width: width, height: 704, dark: dark, name: "app-watch-\(phase)-\(Int(width))-\(dark ? "dark" : "light")") { host in
                        // Native disabled text is intentionally faint and is not
                        // an OCR contract. Measure available actions only; live
                        // AX/keyboard checks remain a separate verification.
                        let title = phase == "waiting" ? "Waiting to watch app changes" : phase == "starting" ? "Getting ready to watch" : "Nothing left behind to review"
                        let labels = (phase == "watching" ? ["Check", "Stop"] : ["Stop"]) + [title]
                        let rendered = try RenderedViewText.frames(in: host, labels: labels)
                        for label in labels {
                            let frame = try XCTUnwrap(rendered[label], "Missing rendered label: \(label)")
                            XCTAssertGreaterThan(frame.width, 20); XCTAssertGreaterThan(frame.height, 8)
                            XCTAssertTrue(host.bounds.contains(frame))
                        }
                        let stop = try XCTUnwrap(rendered["Stop"])
                        let stopCenterY = host.isFlipped ? stop.midY : host.bounds.height - stop.midY
                        let actionTop = try RenderedViewPixels.firstInkRow(in: host, topRect: CGRect(x: stop.midX - 10, y: stopCenterY - 18, width: 20, height: 36), contrast: 0.025)
                        let contentTop = try RenderedViewPixels.firstInkRow(in: host, topRect: CGRect(x: width / 2 - 40, y: 704 / 3, width: 80, height: 704 / 3))
                        for (name, value) in [("action", actionTop), ("content", contentTop)] {
                            let anchorKey = key + name
                            if let earlier = anchors[anchorKey] { XCTAssertEqual(value, earlier, accuracy: 0.5) }
                            else { anchors[anchorKey] = value }
                            print("APP_WATCH_ANCHOR", phase, key, name, value)
                        }
                    }
                }
            }
        }
        await store.stop()
    }

    func testStoppingAnEarlierAppsRecheckRetainsItsObservationAndDisablesSelection() async throws {
        let (store, _, _, client) = try await fixture()
        let entry = try XCTUnwrap(store.removedApps.selected)
        let presence = try XCTUnwrap(store.removedApps.selection)
        let state = store.appInspection
        let earlier = try XCTUnwrap(state.phase.ready)
        let selected = try XCTUnwrap(earlier.inventory.removablePaths.sorted().first)
        state.selected = [selected]
        await client.holdNextWaits()
        state.inspect(entry.application, presence: presence, client: client)
        await client.waitForStarts(2)
        await client.holdCancellation(refusing: false)
        let stop = try XCTUnwrap(state.stopCheck())
        await client.waitForCancellations(2)
        let view = RemovedAppDetail(store: store, entry: entry)
        var frame: CGRect?
        func checkEarlierFiles(_ host: NSView) throws {
            let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSOutlineView }.first)
            let scroll = try XCTUnwrap(table.enclosingScrollView)
            let bounds = scroll.convert(scroll.bounds, to: host)
            if let frame { XCTAssertEqual(bounds, frame) } else { frame = bounds }
            XCTAssertFalse(try XCTUnwrap(table.dataSource as? AppFilesOutlineCoordinator).selectionEnabled)
            XCTAssertEqual(state.selected, [selected])
            XCTAssertEqual(state.presenceSelection, presence)
            XCTAssertEqual(state.phase.displayed?.id, earlier.id)
            XCTAssertNil(state.phase.ready)
        }
        let stoppingLayout = Result { try render(view, width: 610, height: 540, dark: false, name: "earlier-app-stopping", check: checkEarlierFiles) }
        await client.releaseCancellation(); await stop.value
        try stoppingLayout.get()
        store.inspectRemovedApplication(entry)
        guard case .stopped(_, _, .confirmed) = state.phase else { return XCTFail("Automatic admission restarted the stopped check") }
        try render(view, width: 610, height: 540, dark: false, name: "earlier-app-stopped", check: checkEarlierFiles)
        await client.releaseWaits()
        await store.stop()
    }

    func testFilteringEarlierAppsKeepsTheOpenReportAndItsSelectedPath() async throws {
        let other = AppPresenceFixtureClient.candidate(2, name: "Motion Mixer")
        let (store, backend, feed, inspector) = try await fixture(additional: [other])
        addTeardownBlock { await backend.releaseAll(); await inspector.releaseWaits(); await store.stop(); feed.continuation.finish() }
        let removed = store.removedApps
        let ready = try XCTUnwrap(store.appInspection.phase.ready)
        let open = try XCTUnwrap(removed.selected)
        let path = try XCTUnwrap(ready.inventory.removablePaths.sorted().first)
        store.appInspection.selected = [path]
        let review = PlanRequest(app: open.application.path, appPaths: [path], appInspection: ready.id, source: "native-left-behind")
        XCTAssertTrue(store.ownsAppReview(review, entry: nil))

        for dark in [false, true] {
            let (host, window) = AppLibraryFixture.mount(
                RemovedAppsView(store: store).buttonStyle(EbbButtonStyle())
                    .environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper),
                size: .init(width: 900, height: 640), appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let list = try XCTUnwrap(tables(in: host).first { $0.accessibilityLabel() == "Applications with files to review" })
            let files = try XCTUnwrap(outline(in: host))
            let fileBounds = files.convert(files.bounds, to: host)
            let search = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first)
            let action = try XCTUnwrap(search.action)
            func searchFor(_ value: String) async {
                search.stringValue = value
                XCTAssertTrue(NSApp.sendAction(action, to: search.target, from: search))
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
                host.layoutSubtreeIfNeeded()
            }
            await searchFor("Motion Mixer")
            XCTAssertEqual(list.numberOfRows, 1)
            XCTAssertEqual(list.selectedRow, -1)
            XCTAssertEqual(removed.selected?.id, open.id)
            XCTAssertTrue(outline(in: host) === files)
            XCTAssertEqual(files.convert(files.bounds, to: host), fileBounds)
            let labels = ["Open app outside search", "Show open app", "Motion Mixer", "Review selected files"]
            let words = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(words[label], label) }
            XCTAssertEqual(store.appInspection.phase.ready?.id, ready.id)
            XCTAssertEqual(store.appInspection.selected, [path])
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_LEFT_BEHIND_SEARCH_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let name = dark ? "left-behind-search-dark.png" : "left-behind-search-light.png"
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
            }

            await searchFor("No matching app name")
            XCTAssertEqual(list.numberOfRows, 0)
            XCTAssertTrue(outline(in: host) === files)
            let label = try XCTUnwrap(words["Show open app"])
            let center = CGPoint(x: label.midX, y: label.midY)
            let buttons = AppLibraryFixture.views(host).compactMap { $0 as? NSButton }
            let reveal = try XCTUnwrap(buttons.first { $0.convert($0.bounds, to: host).contains(center) })
            reveal.performClick(nil)
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            host.layoutSubtreeIfNeeded()
            XCTAssertTrue(removed.query.isEmpty)
            XCTAssertEqual(search.stringValue, "")
            XCTAssertTrue(outline(in: host) === files)
            XCTAssertEqual(store.appInspection.phase.ready?.id, ready.id)
            XCTAssertEqual(list.numberOfRows, 2)
            XCTAssertGreaterThanOrEqual(list.selectedRow, 0)
            XCTAssertEqual(store.appInspection.selected, [path])
        }
        removed.selectedID = other.id
        XCTAssertFalse(store.inspectRemovedApplication(open, force: true))
        XCTAssertFalse(store.ownsAppReview(review, entry: nil), "A prepared request for another earlier app has no current selection")
        XCTAssertEqual(store.appInspection.presenceSelection?.candidate, open.id, "A stale detail action cannot restart the earlier app check")
    }

    func testReturningToAnEarlierAppDuringRetirementUsesTheReviewDestination() async throws {
        let other = AppPresenceFixtureClient.candidate(2, name: "Other")
        let (store, _, _, _) = try await fixture(additional: [other])
        store.showAppsPage(.updates)
        store.showApplicationFromReview(.init(name: other.application.name, path: other.application.path, bundleId: other.application.bundleId, applicationMissing: true, complete: true))
        XCTAssertEqual(store.appInspection.presenceSelection?.candidate, other.id)
        XCTAssertEqual(store.appInspection.phase.path, other.application.path)
        XCTAssertTrue(store.appInspection.phase.canStop)
        XCTAssertNil(store.appInspection.phase.ready)
        store.section = .overview
        store.section = .apps
        XCTAssertTrue(store.appInspection.phase.canStop)
        XCTAssertEqual(store.appInspection.presenceSelection?.candidate, other.id)
        await store.stop()
    }

    func testReturningToFullWatchListRestoresTheReadingPositionAndRequiresFreshFileEvidence() async throws {
        let extra = (2...128).map { AppPresenceFixtureClient.candidate($0, name: "Earlier Studio \($0)") }
        let (store, backend, feed, inspector) = try await fixture(additional: extra)
        addTeardownBlock { await backend.releaseAll(); await inspector.releaseWaits(); await store.stop(); feed.continuation.finish() }
        let earlier = try XCTUnwrap(store.appInspection.phase.ready)
        store.appInspection.selected = [try XCTUnwrap(earlier.inventory.cachePaths.first)]
        let openID = try XCTUnwrap(store.removedApps.selectedID)
        let (host, window) = AppLibraryFixture.mount(InstalledAppsView(store: store), size: .init(width: 900, height: 704))
        defer { window.contentView = nil }
        func list() -> NSTableView? {
            tables(in: host).first { $0.accessibilityLabel() == "Applications with files to review" }
        }
        let first = try XCTUnwrap(list())
        let scroll = try XCTUnwrap(first.enclosingScrollView as? NativeFileScrollView)
        XCTAssertEqual(first.numberOfRows, 128)
        let anchor = first.selectedRow < 64 ? 89 : 21
        scroll.restore(to: first.rect(ofRow: anchor).minY + 13)
        scroll.layoutSubtreeIfNeeded()
        let position = scroll.contentView.bounds.minY
        XCTAssertFalse(first.rows(in: first.visibleRect).contains(first.selectedRow))
        store.showAppsPage(.updates)
        host.layoutSubtreeIfNeeded()
        XCTAssertNil(list())
        store.showAppsPage(.leftovers)
        host.layoutSubtreeIfNeeded()
        let returned = try XCTUnwrap(list())
        let restored = try XCTUnwrap(returned.enclosingScrollView as? NativeFileScrollView)
        restored.layoutSubtreeIfNeeded()
        XCTAssertEqual(restored.contentView.bounds.minY, position, accuracy: 0.5)
        XCTAssertEqual(store.removedApps.selectedID, openID)
        XCTAssertNotEqual(store.appInspection.phase.ready?.id, earlier.id)
        var mountedRows = 0
        returned.enumerateAvailableRowViews { _, _ in mountedRows += 1 }
        XCTAssertGreaterThan(mountedRows, 0)
        XCTAssertLessThan(mountedRows, 32)

        let open = try XCTUnwrap(store.removedApps.selected)
        store.showApplicationFromReview(.init(name: open.application.name, path: open.application.path,
                                              bundleId: open.application.bundleId, applicationMissing: true, complete: true))
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(returned.rows(in: returned.visibleRect).contains(returned.selectedRow))
        let sessionPosition = store.removedApps.listPosition
        store.setApplicationObservation(false)
        XCTAssertFalse(store.removedApps.listPosition === sessionPosition)
        XCTAssertNil(store.removedApps.reviewDestination)
    }

    func testEarlierReviewDoesNotOpenAnotherBundleAtTheSamePath() async throws {
        let (store, backend, feed, inspector) = try await fixture()
        addTeardownBlock { await backend.releaseAll(); await inspector.releaseWaits(); await store.stop(); feed.continuation.finish() }
        let current = try XCTUnwrap(store.removedApps.selected)
        store.showAppsPage(.updates)
        let scope = AppReviewScope(name: "Earlier bundle", path: current.application.path, bundleId: "org.example.different",
                                   applicationMissing: true, complete: true)
        store.showApplicationFromReview(scope)
        XCTAssertEqual(store.appsState.page, .leftovers)
        XCTAssertNil(store.removedApps.selected)
        XCTAssertNil(store.removedApps.selection)
        await store.removedApps.refresh().value
        XCTAssertNil(store.removedApps.selected)
        try render(RemovedAppsView(store: store), width: 900, height: 540, dark: false, name: "earlier-bundle-unavailable") { host in
            let labels = try RenderedViewText.frames(in: host, labels: ["Reviewed app unavailable", "Review selected files"])
            XCTAssertNotNil(labels["Reviewed app unavailable"])
            XCTAssertNil(labels["Review selected files"])
        }

        store.removedApps.select(current)
        XCTAssertNil(store.removedApps.reviewDestination)
        XCTAssertEqual(store.removedApps.selection?.candidate, current.id)
        store.removedApps.query = "Unrelated search"
        store.showApplicationFromReview(.init(name: current.application.name, path: current.application.path,
                                              applicationMissing: true, complete: true), earlierBundleId: current.application.bundleId)
        XCTAssertEqual(store.removedApps.selection?.candidate, current.id)
        XCTAssertTrue(store.removedApps.query.isEmpty)
        store.showApplicationFromReview(.init(name: current.application.name, path: current.application.path,
                                              applicationMissing: true, complete: true))
        XCTAssertNil(store.removedApps.selected, "A path alone cannot identify the earlier installation")
        XCTAssertNil(store.appInspection.phase.ready)
    }

    private func fixture(additional: [ApplicationPresenceCandidate] = []) async throws -> (EbbStore, AppPresenceFixtureClient, AppLibraryFeedFixture, AppInspectionFixtureClient) {
        let candidate = AppPresenceFixtureClient.candidate(name: "Archive Studio — customer workspace 東京 — production projects and shared media")
        let backend = AppPresenceFixtureClient(initialCandidates: [candidate] + additional), feed = AppLibraryFeedFixture()
        let removed = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        addTeardownBlock { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: "owned-left-behind-render", session: session)
        let store = EbbStore(removedApps: removed)
        store.connection = .ready(client); store.engineCapabilities = ["direct-app-inspection-v1", "app-observation-review-v1"]
        store.appsState.page = .leftovers; store.section = .apps
        let watched = expectation(description: "Owned historical fixture visible")
        let observation = removed.$phase.sink { if $0 == .watching { watched.fulfill() } }
        removed.start(client: backend, paths: [])
        await fulfillment(of: [watched], timeout: 2); observation.cancel()
        removed.selectedID = candidate.id
        store.watchesRemovedApps = true
        let report = ApplicationInspectionReport(application: candidate.application, locations: [
            ApplicationInspectionLocation(path: "/Users/sample/Library/Caches/org.example.NativeObservation1", relation: "identifier", role: "data", state: "measured", bytes: 52_428_800, alloc: 52_428_800),
            ApplicationInspectionLocation(path: "/Users/sample/Library/Preferences/org.example.NativeObservation1.plist", relation: "identifier", role: "data", state: "measured", bytes: 4096, alloc: 4096),
            ApplicationInspectionLocation(path: "/Users/sample/Library/Group Containers/group.org.example.Studio", relation: "identifier", shared: true, keptBecause: "Shared with other apps and extensions.", role: "data", state: "kept")
        ], complete: true, applicationMissing: true)
        let inspector = AppInspectionFixtureClient(report: report)
        let checked = expectation(description: "Data-only native fixture ready")
        let inspection = store.appInspection.$phase.sink { if $0.ready != nil { checked.fulfill() } }
        store.appInspection.inspect(candidate.application, presence: try XCTUnwrap(removed.selection), client: inspector)
        await fulfillment(of: [checked], timeout: 2); inspection.cancel()
        return (store, backend, feed, inspector)
    }

    private func render<V: View>(_ view: V, width: CGFloat, height: CGFloat, dark: Bool, name: String, check: (NSView) throws -> Void) throws {
        // Keep the typed host local; callers inspect native descendants only.
        let root = view.frame(width: width, height: height).environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper)
        let host = NSHostingView(rootView: root)
        host.frame = CGRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua); window.contentView = host
        defer { window.contentView = nil }
        window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
        if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: rep)
            try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
        }
        try check(host)
    }
    private func outline(in view: NSView) -> NSOutlineView? { if let table = view as? NSOutlineView { return table }; return view.subviews.lazy.compactMap { self.outline(in: $0) }.first }
    private func tables(in view: NSView) -> [NSTableView] { (view as? NSTableView).map { [$0] } ?? view.subviews.flatMap { self.tables(in: $0) } }
}
