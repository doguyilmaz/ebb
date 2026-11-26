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

    func testSavedStorageFirstFrameAndAnIndependentSlowSummaryRead() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdOverviewRead("ages")
        let store = try fixture()
        let (host, window) = AppLibraryFixture.mount(OverviewView(store: store).buttonStyle(EbbButtonStyle()).background(EbbTheme.paper))
        defer { window.contentView = nil }
        let labels = ["What is taking up space", "How old the data is", "More about this scan"]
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
        let pending = try? capture(host, labels: labels, stage: "age-held")
        let map = AppLibraryFixture.views(host).compactMap { $0 as? DiskMapNSView }.first
        let mapFrame = map.map { $0.convert($0.bounds, to: host) }
        await DesktopTransport.shared.release()
        await page.value
        let complete = try capture(host, labels: labels, stage: "completed")
        XCTAssertNotNil(store.ages)
        XCTAssertNotNil(map)
        if let map {
            XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === map })
            XCTAssertEqual(map.convert(map.bounds, to: host), mapFrame)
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
