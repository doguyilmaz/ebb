import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class CurrentCapacityLayoutTests: XCTestCase {
    func testLiveCapacityReplacesOnlyCapacityAndKeepsTheLandingMapStationary() async throws {
        for dark in [false, true] {
            let store = try OverviewFixture.store(), snapshot = try XCTUnwrap(store.status?.last)
            let (host, window) = AppLibraryFixture.mount(OverviewView(store: store).buttonStyle(EbbButtonStyle())
                .environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper))
            defer { window.contentView = nil }
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            host.layoutSubtreeIfNeeded()
            let map = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? DiskMapNSView }.first)
            let before = map.convert(map.bounds, to: host)
            for live in [true, false] {
                if live {
                    await store.capacityState.refresh(snapshot: snapshot) {
                        VolumeCapacity(scanId: snapshot.id, root: snapshot.root, checkedAt: "2026-11-16T12:00:00Z", capacity: 500_000_000_000, used: 400_000_000_000, free: 100_000_000_000)
                    }
                } else { store.capacityState.invalidate() }
                host.layoutSubtreeIfNeeded()
                let labels = [live ? "100 GB" : "20 GB", live ? "available on disk" : "free on disk at last scan", "Disk details", "What is taking up space", "What changed since the previous scan"]
                let frames = try RenderedViewText.frames(in: host, labels: labels)
                for label in labels { XCTAssertNotNil(frames[label], "\(label), live=\(live), dark=\(dark)") }
                XCTAssertEqual(map.convert(map.bounds, to: host), before)
                XCTAssertFalse(SourcesFixture.views(host).contains { $0 is NSScrollView })
                XCTAssertEqual(store.volume?.free, 20_000_000_000)
                XCTAssertEqual(store.status?.last, snapshot)
                if let directory = ProcessInfo.processInfo.environment["EBB_LANDING_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("capacity-\(live ? "current" : "snapshot")-\(dark ? "dark" : "light").png"))
                }
            }
        }
    }

    func testExpandedDetailsKeepCurrentCapacitySeparateFromScanCoverage() async throws {
        let store = try OverviewFixture.store(), snapshot = try XCTUnwrap(store.status?.last)
        await store.capacityState.refresh(snapshot: snapshot) {
            VolumeCapacity(scanId: snapshot.id, root: snapshot.root, checkedAt: "2026-11-16T12:00:00Z", capacity: 500_000_000_000, used: 400_000_000_000, free: 100_000_000_000)
        }
        let (host, window) = AppLibraryFixture.mount(ExpandedChartPane(store: store, chart: .capacity).buttonStyle(EbbButtonStyle()))
        defer { window.contentView = nil }
        let labels = ["100 GB", "400 GB", "500 GB", "12 GB", "Capacity checked", "Scan coverage", "Included in the scan", "Restore layout"]
        let frames = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertNotNil(frames[label], label) }
    }
}
