import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class StorageScanLightTests: XCTestCase {
    func testScanLightUsesOnlyOccupiedCellsAndReusesTheirMask() throws {
        let size = CGSize(width: 400, height: 40)
        let grid = StorageMosaicField.Grid(size: size, rows: 7, columns: 70)
        let view = StorageScanLightView(frame: CGRect(origin: .zero, size: size))
        let window = NSWindow(contentRect: view.bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = view
        defer { window.contentView = nil }
        func update(_ fraction: Double?, active: Bool = true) {
            view.update(grid: grid, used: 0..<417, dark: true, fraction: fraction, active: active)
        }
        update(0.25)
        let mask = try XCTUnwrap(view.layer?.mask as? CAShapeLayer)
        let path = try XCTUnwrap(mask.path)
        let crest = try XCTUnwrap(view.layer?.sublayers?.first as? CAGradientLayer)
        for i in 0..<490 {
            let rect = grid.cell(i, free: i >= 417)
            XCTAssertEqual(path.contains(CGPoint(x: rect.midX, y: rect.midY)), i < 417)
            XCTAssertFalse(path.contains(CGPoint(x: rect.maxX + 0.2, y: rect.midY)))
        }
        XCTAssertNil(view.hitTest(CGPoint(x: 75, y: 20)))
        for n in 26...99 { update(Double(n) / 100) }
        XCTAssertTrue(mask.path === path)
        XCTAssertEqual(crest.position.x, 60 * grid.dx * 0.99, accuracy: 0.01)
        XCTAssertNotNil(crest.animation(forKey: "advance"))
        update(1)
        XCTAssertEqual(crest.opacity, 0)
        XCTAssertNotNil(crest.animation(forKey: "settle"))
        update(nil)
        XCTAssertEqual(crest.opacity, 1)
        XCTAssertNil(crest.animation(forKey: "settle"))
        XCTAssertNotNil(crest.animation(forKey: "sweep"))
        XCTAssertNil(crest.animation(forKey: "advance"))
        update(nil, active: false)
        XCTAssertTrue(crest.isHidden)
        XCTAssertNil(crest.animationKeys())
        update(nil)
        window.contentView = nil
        XCTAssertNil(crest.animationKeys())
    }

    func testOnlyTheVisibleMatchingScanLightsTheStorageHeader() throws {
        let store = try OverviewFixture.store()
        let last = try XCTUnwrap(store.status?.last)
        func scan(_ root: String) {
            store.accept(Status(version: "1.0.0", scan: .init(running: true, root: root,
                progress: .init(files: 40, estimatedItems: 100)), last: last, defaultRoot: last.root,
                fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true))
        }
        scan("/OtherDisk")
        let (host, window) = AppLibraryFixture.mount(OverviewView(store: store))
        defer { window.contentView = nil }
        func overlay() -> StorageScanLightView? {
            window.layoutIfNeeded()
            host.layoutSubtreeIfNeeded()
            return SourcesFixture.views(host).compactMap { $0 as? StorageScanLightView }.first
        }
        XCTAssertNil(overlay())
        scan(last.root)
        let light = try XCTUnwrap(overlay())
        let frame = light.convert(light.bounds, to: host)
        XCTAssertEqual(frame.height, 40)
        XCTAssertTrue(host.bounds.contains(frame))
        store.progress = .init(files: 65, estimatedItems: 100)
        XCTAssertTrue(overlay() === light)
        XCTAssertEqual(light.convert(light.bounds, to: host), frame)
        store.statusUnavailable = true
        XCTAssertNil(overlay())
    }

    func testScanningChangesUsedCellsWithoutChangingFreeSpaceOrLayout() async throws {
        let store = try OverviewFixture.store()
        let snapshot = try XCTUnwrap(store.status?.last)
        await store.capacityState.refresh(snapshot: snapshot) {
            VolumeCapacity(scanId: snapshot.id, root: snapshot.root, checkedAt: "2026-11-16T12:00:00Z",
                           capacity: 494_380_000_000, used: 472_860_000_000, free: 21_520_000_000)
        }
        for dark in [true, false] {
            let live = LiveScanState()
            let summary = StorageCapacitySummary(disk: store.volume, snapshot: snapshot, readPhase: .ready,
                state: store.capacityState, scan: live, showDetails: {})
                .padding(.horizontal, 20).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
                .environment(\.colorScheme, dark ? .dark : .light)
            let (host, window) = AppLibraryFixture.mount(summary, size: CGSize(width: 575, height: 112),
                appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let overlay = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? StorageScanLightView }.first)
            let frame = overlay.convert(overlay.bounds, to: host)
            let free = CGRect(x: frame.maxX - 12, y: frame.minY, width: 12, height: frame.height)
            let before = try RenderedViewPixels.bytes(in: host, region: frame)
            let unused = try RenderedViewPixels.bytes(in: host, region: free)
            for count in [0, 20, 53, 78, 98] {
                if count > 0 { live.progress = .init(files: UInt64(count), estimatedItems: 100) }
                host.layoutSubtreeIfNeeded()
                XCTAssertEqual(overlay.convert(overlay.bounds, to: host), frame)
                XCTAssertTrue(try RenderedViewPixels.bytes(in: host, region: free) == unused)
                try renderFixture(host, name: "grid-\(dark ? "dark" : "light")-\(count)")
            }
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                XCTAssertFalse(try RenderedViewPixels.bytes(in: host, region: frame) == before)
            }
            live.command = .stopping
            host.layoutSubtreeIfNeeded()
            XCTAssertTrue(try RenderedViewPixels.bytes(in: host, region: frame) == before)
        }
    }
}
