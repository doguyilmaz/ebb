import AppKit
import Combine
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class OverviewFirstEntryTests: XCTestCase {
    private func fixture() throws -> EbbStore {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "owned-fixture", session: URLSession(configuration: configuration))
        let store = EbbStore()
        store.connection = .ready(client)
        store.status = Status(version: "1.0.0", scan: .init(running: false),
                              last: Meta(id: "owned", time: "2026-11-15T12:00:00Z", root: "/scan", used: 400, free: 600, scanned: 100, files: 1),
                              defaultRoot: "/scan", fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true)
        return store
    }

    func testCleanupEntryReusesOnlyTheVerifiedStorageRead() async throws {
        let transport = DesktopTransport.shared
        for scanID in ["owned", "other", nil] as [String?] {
            await transport.reset()
            let findings = CleanupWorkspaceFixture.findings().filter { !$0.ignored }
            await transport.returnFindings(.init(findings: findings, scanId: scanID))
            let store = try fixture()
            await store.load()
            let original = store.findingsState.read.id
            store.section = .findings
            await store.load()
            let reads = await transport.count("findings")
            XCTAssertEqual(reads, scanID == "owned" ? 1 : 2)
            XCTAssertEqual(store.findingsState.read.id == original, scanID == "owned")
            XCTAssertEqual(store.findings, findings)
            if scanID == "other" { XCTAssertFalse(store.canReviewCleanupFindings) }
            await store.stop()
        }
    }

    func testLeavingStorageDuringRefreshRequiresANewCleanupRead() async throws {
        let transport = DesktopTransport.shared
        await transport.reset()
        await transport.returnFindings(.init(scanId: "owned"))
        let store = try fixture()
        await store.load()
        let previous = store.findingsState.read.id
        await transport.holdOverviewRead("findings")
        let refresh = Task { await store.load(force: true) }
        await transport.waitUntilHeld()
        store.section = .findings
        await store.load()
        let current = store.findingsState.read.id
        await transport.release()
        await refresh.value
        let reads = await transport.count("findings")
        XCTAssertEqual(reads, 3)
        XCTAssertNotEqual(previous, current)
        XCTAssertEqual(store.findingsState.read.id, current)
        XCTAssertTrue(store.canReviewCleanupFindings)
        await store.stop()
    }

    func testSharedCleanupReadHonorsIgnoredScopeAndRefreshesAfterFailure() async throws {
        let transport = DesktopTransport.shared
        await transport.reset()
        let entries = CleanupWorkspaceFixture.findings()
        await transport.returnFindings(.init(findings: entries.filter { !$0.ignored }, scanId: "owned"))
        let store = try fixture()
        await store.load()
        let original = store.findingsState.read.id
        store.section = .findings
        store.findingsState.showIgnored = true
        await transport.returnFindings(.init(findings: entries, scanId: "owned"))
        await store.load()
        XCTAssertNotEqual(store.findingsState.read.id, original)
        XCTAssertTrue(store.findingsState.read.includesIgnored)
        XCTAssertTrue(store.findingsState.all.contains(where: \.ignored))
        store.findingsState.showIgnored = false
        store.section = .overview
        await transport.failFindings(true)
        await store.load(force: true)
        XCTAssertFalse(store.canReviewCleanupFindings)
        XCTAssertFalse(store.findings.isEmpty)
        store.section = .findings
        await transport.failFindings(false)
        await store.load()
        let reads = await transport.count("findings")
        XCTAssertEqual(reads, 4)
        XCTAssertTrue(store.canReviewCleanupFindings)
        XCTAssertFalse(store.findingsState.read.includesIgnored)
        await store.stop()
    }

    func testSavedStorageFirstFrameAndAnIndependentSlowSummaryRead() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdOverviewRead("ages")
        let store = try fixture()
        let (host, window) = AppLibraryFixture.mount(OverviewView(store: store).buttonStyle(EbbButtonStyle()).background(EbbTheme.paper))
        defer { window.contentView = nil }
        let labels = ["What is taking up space", "How old the data is", "What changed since the previous scan"]
        let initial = try capture(host, labels: labels, stage: "before-read")
        for label in labels { XCTAssertNotNil(initial.labels[label], "Saved scan first frame: \(label)") }

        let ready = expectation(description: "Capacity and chart publish while the age response is still held")
        let subscription = Publishers.CombineLatest(store.$volume, store.$overviewSlice).first { $0.0 != nil && $0.1 != nil }.sink { _ in ready.fulfill() }
        let page = Task { await store.load() }
        await DesktopTransport.shared.waitUntilHeld()
        await fulfillment(of: [ready], timeout: 2)
        XCTAssertNotNil(store.volume)
        XCTAssertNotNil(store.overviewSlice)
        XCTAssertNil(store.ages)
        XCTAssertEqual(store.overviewPhase(.map), .ready)
        XCTAssertEqual(store.overviewPhase(.ages), .pending)
        let pending = try? capture(host, labels: labels, stage: "age-held")
        let surface = AppLibraryFixture.views(host).compactMap { $0 as? OverviewMapNSView }.first
        let mapFrame = surface.map { $0.convert($0.bounds, to: host) }
        XCTAssertEqual(surface?.map.isInteractive, true)
        await DesktopTransport.shared.release()
        await page.value
        let complete = try capture(host, labels: labels, stage: "completed")
        XCTAssertNotNil(store.ages)
        if let surface {
            XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === surface })
            XCTAssertEqual(surface.convert(surface.bounds, to: host), mapFrame)
            XCTAssertTrue(surface.map.isInteractive)
        }
        for label in labels {
            if initial.labels[label] != nil, let pending, pending.labels[label] != nil, let finished = complete.labels[label] {
                // OCR locates the heading. The painted pixels detect motion.
                let region = finished.insetBy(dx: -2, dy: -2)
                let expected = try RenderedViewPixels.bytes(in: complete.bitmap, pointSize: host.bounds.size, topRect: region)
                for stage in [initial.bitmap, pending.bitmap] {
                    XCTAssertEqual(try RenderedViewPixels.bytes(in: stage, pointSize: host.bounds.size, topRect: region), expected, label)
                }
            } else { XCTFail("Heading must remain visible before, during and after the read: \(label)") }
        }
        withExtendedLifetime(subscription) {}
        await store.stop()
    }

    func testMountingStorageDuringAnExistingReadKeepsTheSavedDashboardVisible() async throws {
        let transport = DesktopTransport.shared
        await transport.reset()
        await transport.holdOverviewRead("ages")
        let store = try fixture()
        store.sectionHoldNanoseconds = 8_000_000_000
        addTeardownBlock { await transport.release(); await store.stop() }
        let page = Task { await store.load() }
        await transport.waitUntilHeld()
        XCTAssertTrue(store.loading)
        XCTAssertNotNil(store.status?.last)

        let (host, window) = AppLibraryFixture.mount(OverviewView(store: store)
            .transaction { $0.disablesAnimations = true }.background(EbbTheme.paper))
        defer { window.contentView = nil }
        let anchors = ["What is taking up space", "How old the data is", "What changed since the previous scan"]
        let labels = anchors + ["Start scan", "See where"]
        let pending = try capture(host, labels: labels, stage: "mounted-during-read")
        XCTAssertNil(pending.labels["Start scan"])
        XCTAssertNil(pending.labels["See where"])
        XCTAssertFalse(AppLibraryFixture.views(host).contains { $0 is NSScrollView })

        await transport.release()
        await page.value
        let ready = try capture(host, labels: labels, stage: "mounted-during-read-ready")
        for label in anchors {
            let region = try XCTUnwrap(ready.labels[label], label).insetBy(dx: -2, dy: -2)
            XCTAssertNotNil(pending.labels[label], label)
            XCTAssertEqual(try RenderedViewPixels.bytes(in: pending.bitmap, pointSize: host.bounds.size, topRect: region),
                           try RenderedViewPixels.bytes(in: ready.bitmap, pointSize: host.bounds.size, topRect: region), label)
        }
        XCTAssertNil(ready.labels["Start scan"])
        XCTAssertFalse(AppLibraryFixture.views(host).contains { $0 is NSScrollView })
    }

    func testFirstScanOpensItsFolderMapWhileTheAgeReadIsStillPending() async throws {
        let transport = DesktopTransport.shared
        for (scheme, size) in [(ColorScheme.light, CGSize(width: 1112, height: 704)),
                               (.dark, CGSize(width: 1292, height: 812))] {
            await transport.reset()
            await transport.holdOverviewRead("ages")
            let store = try fixture()
            let scanned = try XCTUnwrap(store.status)
            store.accept(Status(version: scanned.version, scan: .init(running: false), defaultRoot: scanned.defaultRoot,
                                fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true))
            store.sectionHoldNanoseconds = 8_000_000_000
            let (host, window) = AppLibraryFixture.mount(OverviewView(store: store).buttonStyle(EbbButtonStyle())
                .environment(\.colorScheme, scheme).transaction { $0.disablesAnimations = true }.background(EbbTheme.paper),
                size: size, appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            addTeardownBlock { await transport.release(); await store.stop() }
            store.accept(scanned)

            let mapReady = expectation(description: "The first scan map publishes independently")
            let observation = store.$overviewReads.first { $0[.map] == .ready }.sink { _ in mapReady.fulfill() }
            let page = Task { await store.load() }
            await transport.waitUntilHeld()
            await fulfillment(of: [mapReady], timeout: 3)
            observation.cancel()
            let labels = ["What is taking up space", "How old the data is", "What changed since the previous scan"]
            let waiting = try capture(host, labels: labels + ["Preparing your results"], stage: "first-scan-map-\(scheme)")
            let map = AppLibraryFixture.views(host).compactMap { $0 as? OverviewMapNSView }.first
            let frame = map.map { host.convert($0.bounds, from: $0) }
            XCTAssertEqual(store.overviewPhase(.ages), .pending)
            XCTAssertNil(waiting.labels["Preparing your results"])
            XCTAssertEqual(map?.map.isInteractive, true)
            XCTAssertFalse(AppLibraryFixture.views(host).contains { $0 is NSScrollView })

            await transport.release()
            await page.value
            let settled = try capture(host, labels: labels, stage: "first-scan-settled-\(scheme)")
            XCTAssertEqual(store.overviewPhase(.ages), .ready)
            if let map {
                XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === map })
                XCTAssertEqual(host.convert(map.bounds, from: map), frame)
            }
            for label in labels {
                let region = try XCTUnwrap(settled.labels[label], label).insetBy(dx: -2, dy: -2)
                XCTAssertNotNil(waiting.labels[label], label)
                XCTAssertEqual(try RenderedViewPixels.bytes(in: waiting.bitmap, pointSize: size, topRect: region),
                               try RenderedViewPixels.bytes(in: settled.bitmap, pointSize: size, topRect: region), label)
            }
            await store.stop()
        }
    }

    func testAnAgeReadFailureDoesNotDiscardHealthyStorageData() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.failAges(true)
        let store = try fixture()
        await store.load()
        XCTAssertNotNil(store.volume)
        XCTAssertNotNil(store.overviewSlice)
        XCTAssertNil(store.ages)
        XCTAssertNil(store.error)
        XCTAssertEqual(store.overviewPhase(.ages), .failed("Fixture age read failed"))
        let (host, window) = AppLibraryFixture.mount(OverviewView(store: store).buttonStyle(EbbButtonStyle()).background(EbbTheme.paper))
        defer { window.contentView = nil }
        let labels = ["File ages unavailable", "Retry file ages", "Disk details", "What is taking up space"]
        let shown = try capture(host, labels: labels, stage: "age-failed")
        for label in labels { XCTAssertNotNil(shown.labels[label], label) }
        await DesktopTransport.shared.failAges(false)
        await store.load()
        XCTAssertEqual(store.overviewPhase(.ages), .ready)
        XCTAssertNotNil(store.ages)
        let counts = await (DesktopTransport.shared.count("ages"), DesktopTransport.shared.count("volume"), DesktopTransport.shared.count("tree"))
        XCTAssertEqual(counts.0, 2)
        XCTAssertEqual(counts.1, 1)
        XCTAssertEqual(counts.2, 1)

        // A forced refresh starts with a completed page cache. A partial failure
        // must make the same retry action reachable without refetching good data.
        await DesktopTransport.shared.failAges(true)
        await store.load(force: true)
        XCTAssertEqual(store.overviewPhase(.ages), .failed("Fixture age read failed"))
        await DesktopTransport.shared.failAges(false)
        await store.load()
        XCTAssertEqual(store.overviewPhase(.ages), .ready)
        let refreshed = await (DesktopTransport.shared.count("ages"), DesktopTransport.shared.count("volume"), DesktopTransport.shared.count("tree"))
        XCTAssertEqual(refreshed.0, 4)
        XCTAssertEqual(refreshed.1, 2)
        XCTAssertEqual(refreshed.2, 2)
        await store.stop()
    }

    func testAnOlderDashboardReadCannotPublishAfterScanReplacement() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdOverviewRead("ages")
        let store = try fixture()
        let page = Task { await store.load() }
        await DesktopTransport.shared.waitUntilHeld()
        store.accept(Status(version: "1.0.0", scan: .init(running: false),
                            last: Meta(id: "replacement", time: "2026-11-16T12:00:00Z", root: "/scan", used: 450, free: 550),
                            defaultRoot: "/scan", fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true))
        await DesktopTransport.shared.release()
        await page.value
        XCTAssertEqual(store.overviewPhase(.ages), .pending)
        XCTAssertNil(store.ages)
        await store.load()
        XCTAssertEqual(store.overviewPhase(.ages), .ready)
        XCTAssertNil(store.latestDiff)
        await store.loadOverviewComparison()
        XCTAssertEqual(store.latestDiff?.to.id, "replacement")
        await store.stop()
    }

    func testRapidPageChangesKeepTheMapFrameAndRetireOutgoingSurfaces() async throws {
        let store = try OverviewFixture.store()
        store.history = [try XCTUnwrap(store.status?.last)]
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store), size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        func maps() -> [OverviewMapNSView] {
            host.layoutSubtreeIfNeeded()
            return AppLibraryFixture.views(host).compactMap { $0 as? OverviewMapNSView }
        }
        let first = try XCTUnwrap(maps().first)
        let frame = host.convert(first.bounds, from: first)
        for page in [SidebarSection.history, .overview, .history, .overview] {
            store.section = page
            XCTAssertEqual(store.displayedSection, page)
            let visible = maps()
            XCTAssertEqual(visible.count, page == .overview ? 1 : 0, "The outgoing chart must retire on the first layout")
            for map in visible { XCTAssertEqual(host.convert(map.bounds, from: map), frame) }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(maps().count, 1)
        store.section = .history
        let deadline = ProcessInfo.processInfo.systemUptime + 1
        while !maps().isEmpty && ProcessInfo.processInfo.systemUptime < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(maps().isEmpty)
        await store.stop()
    }

    func testPendingNavigationDoesNotRelabelTheVisibleDashboardAsRefreshing() async throws {
        let store = try OverviewFixture.store()
        store.history = []
        store.sectionHoldNanoseconds = 8_000_000_000
        let (host, window) = AppLibraryFixture.mount(OverviewView(store: store).background(EbbTheme.paper))
        defer { window.contentView = nil }
        store.section = .history
        XCTAssertEqual(store.displayedSection, .overview)
        let labels = ["Scan location", "Showing saved scan", "Choose an item to explore", "Updating scan details"]
        let held = try capture(host, labels: labels, stage: "navigation-held")
        XCTAssertNotNil(held.labels["Scan location"])
        XCTAssertNotNil(held.labels["Choose an item to explore"])
        XCTAssertNil(held.labels["Showing saved scan"])
        XCTAssertNil(held.labels["Updating scan details"])
        store.section = .overview
        await store.stop()
    }

    func testSameLocationReplacementKeepsTheEarlierDashboardTogetherUntilNewReadsSettle() async throws {
        let transport = DesktopTransport.shared
        await transport.reset()
        let store = try OverviewFixture.store()
        let client = try XCTUnwrap(fixture().client)
        store.connection = .ready(client)
        store.sectionHoldNanoseconds = 8_000_000_000
        let original = try XCTUnwrap(store.status?.last)
        await transport.reportTree(at: original.root)
        await transport.holdOverviewRead("ages")
        addTeardownBlock { await transport.release(); await store.stop() }

        let (host, window) = AppLibraryFixture.mount(OverviewView(store: store).buttonStyle(EbbButtonStyle())
            .transaction { $0.disablesAnimations = true }.background(EbbTheme.paper), size: CGSize(width: 1112, height: 704))
        defer { window.contentView = nil }
        let surface = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? OverviewMapNSView }.first)
        XCTAssertTrue(surface.map.isInteractive)
        XCTAssertEqual(surface.rows.first?.part.node.name, "Projects")
        let openEarlierFolder = surface.map.open
        let inspectEarlierFile = surface.map.inspect
        let frame = host.convert(surface.bounds, from: surface)

        let replacement = Meta(id: "replacement", time: "2026-11-16T12:00:00Z", root: original.root,
                               used: 450, free: 550, scanned: 100, files: 1)
        store.invalidateResults() // scan.done precedes the replacement status response
        XCTAssertEqual(store.previousDashboard?.snapshot, original)
        store.accept(Status(version: "1.0.0", scan: .init(running: false), last: replacement,
                            defaultRoot: original.root, fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true))
        let partial = expectation(description: "Replacement map and capacity finish before the age read")
        let reads = store.$overviewReads.first { $0[.map] == .ready && $0[.capacity] == .ready }.sink { _ in partial.fulfill() }
        let page = Task { await store.load() }
        await transport.waitUntilHeld()
        await fulfillment(of: [partial], timeout: 3)
        reads.cancel()
        let labels = ["Opening the new scan", "Showing saved scan", "Projects", "Over 3 years", "12 GB scanned"]
        let held = try capture(host, labels: labels, stage: "same-location-replacement-held")
        for label in labels { XCTAssertNotNil(held.labels[label], label) }
        XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === surface })
        XCTAssertEqual(host.convert(surface.bounds, from: surface), frame)
        XCTAssertEqual(surface.rows.first?.part.node.name, "Projects")
        XCTAssertFalse(surface.map.isInteractive)
        openEarlierFolder(original.root + "/Projects")
        inspectEarlierFile(original.root + "/retired.mov")
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        XCTAssertEqual(store.section, .overview)
        XCTAssertNil(store.pendingFolderPath)
        XCTAssertNil(store.exploreState.detailTarget)

        await transport.release()
        await page.value
        let scanned = "\(DiskFormat.bytes(replacement.scanned)) scanned"
        let completed = try capture(host, labels: [scanned, "Scan location", "Opening the new scan", "Choose an item to explore"], stage: "same-location-replacement-ready")
        XCTAssertNotNil(completed.labels[scanned])
        XCTAssertNotNil(completed.labels["Scan location"])
        XCTAssertNil(completed.labels["Opening the new scan"])
        XCTAssertNil(completed.labels["Choose an item to explore"])
        XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === surface })
        XCTAssertEqual(host.convert(surface.bounds, from: surface), frame)
        XCTAssertTrue(surface.map.isInteractive)
        XCTAssertTrue(surface.rows.isEmpty)
        XCTAssertNil(store.previousDashboard)
    }

    func testTheSameScanReadDeadlineReleasesAnEarlierDashboard() async throws {
        let store = try OverviewFixture.store()
        store.sectionHoldNanoseconds = 60_000_000
        let (host, window) = AppLibraryFixture.mount(OverviewView(store: store).buttonStyle(EbbButtonStyle())
            .transaction { $0.disablesAnimations = true }.background(EbbTheme.paper), size: CGSize(width: 1112, height: 704))
        defer { window.contentView = nil }
        XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 is OverviewMapNSView })
        store.invalidateResults()
        XCTAssertNotNil(store.previousDashboard)

        let timeout = DispatchTime.now().uptimeNanoseconds + 2_000_000_000
        while store.previousDashboard != nil, DispatchTime.now().uptimeNanoseconds < timeout {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertNil(store.previousDashboard)
        XCTAssertEqual(store.overviewPhase(.map), .pending)
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        let labels = ["Scan location", "Reading folder map", "What changed since the previous scan"]
        let reading = try capture(host, labels: labels + ["Choose an item to explore"], stage: "same-scan-read-deadline")
        for label in labels { XCTAssertNotNil(reading.labels[label], label) }
        XCTAssertNil(reading.labels["Choose an item to explore"])
        XCTAssertFalse(AppLibraryFixture.views(host).contains { $0 is NSScrollView })
        await store.stop()
    }

    func testDisclosedStorageLoadsAndRetriesTheExactScanComparison() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.failComparison(true)
        let store = try fixture()
        await store.load()
        let before = await DesktopTransport.shared.count("diff")
        XCTAssertEqual(before, 0)

        let unavailable = expectation(description: "The opened comparison reports its own failure")
        let failure = store.$overviewReads.first { $0[.comparison]?.error != nil }.sink { _ in unavailable.fulfill() }
        let (_, window) = AppLibraryFixture.mount(OverviewView(store: store, showDetails: true))
        defer { window.contentView = nil }
        await fulfillment(of: [unavailable], timeout: 3)
        XCTAssertNil(store.latestDiff)
        XCTAssertNotNil(store.overviewSlice)

        await DesktopTransport.shared.failComparison(false)
        let published = expectation(description: "Retry publishes the requested comparison")
        let success = store.$latestDiff.first { $0?.to.id == "owned" }.sink { _ in published.fulfill() }
        store.retryOverviewComparison()
        await fulfillment(of: [published], timeout: 3)
        XCTAssertEqual(store.overviewPhase(.comparison), .ready)
        let after = await DesktopTransport.shared.count("diff")
        XCTAssertEqual(after, 2)
        withExtendedLifetime((failure, success)) {}
        await store.stop()
    }

    func testDisclosureDoesNotPublishAnInFlightComparisonForAReplacedScan() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdComparison()
        let store = try fixture()
        let comparison = Task { await store.loadOverviewComparison() }
        await DesktopTransport.shared.waitUntilHeld()
        store.accept(Status(version: "1.0.0", scan: .init(running: false),
                            last: Meta(id: "replacement", time: "2026-11-16T12:00:00Z", root: "/scan"),
                            defaultRoot: "/scan", fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true))
        await DesktopTransport.shared.release()
        await comparison.value
        XCTAssertNil(store.latestDiff)
        XCTAssertEqual(store.overviewPhase(.comparison), .pending)
        await store.loadOverviewComparison()
        XCTAssertEqual(store.latestDiff?.to.id, "replacement")
        await store.stop()
    }

    private func capture(_ host: NSView, labels: [String], stage: String) throws -> (labels: [String: CGRect], bitmap: NSBitmapImageRep) {
        host.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        if let directory = ProcessInfo.processInfo.environment["EBB_STORAGE_ENTRY_RENDER_DIR"] {
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent(stage + ".png"))
        }
        return (try RenderedViewText.frames(in: host, labels: labels), bitmap)
    }
}
