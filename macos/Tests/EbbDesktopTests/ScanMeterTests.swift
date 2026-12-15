import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ScanMeterTests: XCTestCase {
    func testEstimateLeavesRoomUntilEnumerationEnds() throws {
        let legacy = try JSONDecoder().decode(EbbCore.Progress.self, from: Data(
            #"{"dirs":5,"files":40,"bytes":0,"problems":0,"path":"","elapsedMs":0}"#.utf8))
        XCTAssertNil(ScanMeter.fraction(legacy))
        XCTAssertNil(ScanMeter.fraction(nil))
        XCTAssertNil(ScanMeter.fraction(.init(phase: "checking-changes", estimatedItems: 100)))
        XCTAssertNil(ScanMeter.fraction(.init(files: 5, estimatedItems: 0)))
        XCTAssertNil(ScanMeter.fraction(.init(phase: "reading-files", estimatedItems: 100)))
        XCTAssertEqual(ScanMeter.fraction(.init(dirs: 10, files: 40, estimatedItems: 100)), 0.5)
        var last = 0.0
        for files: UInt64 in [1, 50, 79, 80, 81, 100, 150, 2000, .max] {
            let fraction = try XCTUnwrap(ScanMeter.fraction(.init(files: files, estimatedItems: 100)))
            XCTAssertGreaterThan(fraction, last)
            XCTAssertLessThan(fraction, 1)
            last = fraction
        }
        XCTAssertEqual(ScanMeter.fraction(.init(phase: "analyzing")), 1)
    }

    func testJoiningAnActiveScanDoesNotRewindNewerEvents() throws {
        let store = try OverviewFixture.store()
        let initial = EbbCore.Progress(files: 48, estimatedItems: 100)
        let status = Status(version: "1.0.0", scan: .init(running: true, root: "/SampleDisk", progress: initial),
            defaultRoot: "/SampleDisk", fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true)
        store.accept(status)
        XCTAssertEqual(store.progress, initial)
        store.progress = .init(files: 80, estimatedItems: 100)
        store.accept(status)
        XCTAssertEqual(store.progress?.files, 80)
    }

    func testTitlebarLocationStaysInPlaceFromIdleThroughCompletion() throws {
        let store = try OverviewFixture.store()
        let saved = try XCTUnwrap(store.status)
        let (host, window) = AppLibraryFixture.mount(WorkspaceContextBar(store: store)
            .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper), size: CGSize(width: 410, height: 52))
        defer { window.contentView = nil }
        func location() throws -> Data {
            host.layoutSubtreeIfNeeded()
            return try RenderedViewPixels.bytes(in: host, region: CGRect(x: 38, y: 4, width: 128, height: 23))
        }
        let initial = try location()
        store.accept(Status(version: saved.version, scan: .init(running: true, root: saved.defaultRoot,
            progress: .init(files: 50, estimatedItems: 100)), last: saved.last, defaultRoot: saved.defaultRoot,
            fullDiskAccess: true, access: saved.access, askAvailable: false, sandboxed: true))
        XCTAssertEqual(try location(), initial)
        store.progress = .init(files: 100, phase: "analyzing")
        XCTAssertEqual(try location(), initial)
        store.accept(saved)
        XCTAssertEqual(try location(), initial)
    }

    func testTitlebarDropsTheMeterOnDisconnectAndRecoversWithoutRemounting() throws {
        let store = try OverviewFixture.store()
        let running = Status(version: "1.0.0", scan: .init(running: true, root: "/SampleDisk",
            progress: .init(files: 300)), last: store.status?.last, defaultRoot: "/SampleDisk",
            fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true)
        store.accept(running)
        let (host, window) = AppLibraryFixture.mount(WorkspaceContextBar(store: store),
            size: CGSize(width: 410, height: 52))
        defer { window.contentView = nil }
        func meter() -> ScanMeterView? {
            window.layoutIfNeeded()
            host.layoutSubtreeIfNeeded()
            return SourcesFixture.views(host).compactMap { $0 as? ScanMeterView }.first
        }
        let original = try XCTUnwrap(meter())
        store.statusUnavailable = true
        store.progress = nil
        XCTAssertNil(meter())
        XCTAssertNil(original.layer?.sublayers?.first?.animationKeys())
        store.accept(running)
        XCTAssertNotNil(meter())
    }

    func testUnavailableEngineDoesNotShowAnActiveMeterOrFolderPreview() throws {
        let store = try OverviewFixture.store()
        store.statusUnavailable = true
        store.engineCapabilities.insert("live-folders-v1")
        store.status = Status(version: "1.0.0", scan: .init(running: true, root: "/SampleDisk"),
            defaultRoot: "/SampleDisk", fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true)
        let bar = WorkspaceContextBar(store: store).frame(width: 410, height: 52)
        for view in [AnyView(bar), AnyView(ScanWelcomeView(store: store)),
                     AnyView(ScanDetailsView(store: store, root: "/SampleDisk", chooseLocation: {}))] {
            let (host, window) = AppLibraryFixture.mount(view.foregroundStyle(EbbTheme.ink).background(EbbTheme.paper))
            defer { window.contentView = nil }
            XCTAssertFalse(SourcesFixture.views(host).contains { $0 is ScanMeterView })
            let label = "Scan status unavailable"
            XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: [label], retryMissing: true)[label])
        }
    }

    func testProgressFitsTitlebarAndFirstScanAndStopsMoving() throws {
        let store = try OverviewFixture.store()
        store.accept(Status(version: "1.0.0", scan: .init(running: true, root: "/SampleDisk",
            progress: .init(dirs: 50_000, files: 670_000, estimatedItems: 1_000_000)),
            defaultRoot: "/SampleDisk", fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true))
        for scheme in [ColorScheme.light, .dark] {
            let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            for titlebar in [true, false] {
                let size = titlebar ? CGSize(width: 410, height: 52) : CGSize(width: 1112, height: 704)
                let view = titlebar ? AnyView(WorkspaceContextBar(store: store)) : AnyView(ScanWelcomeView(store: store))
                let (host, window) = AppLibraryFixture.mount(view.frame(width: size.width, height: size.height)
                    .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper).environment(\.colorScheme, scheme),
                    size: size, appearance: appearance)
                defer { window.contentView = nil }
                let meter = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? ScanMeterView }.first)
                let frame = meter.convert(meter.bounds, to: host)
                XCTAssertTrue(host.bounds.contains(frame))
                XCTAssertGreaterThan(frame.width, titlebar ? 300 : 100)
                XCTAssertGreaterThanOrEqual(frame.height, 5)
                let fill = try XCTUnwrap(meter.layer?.sublayers?.first)
                XCTAssertEqual(fill.bounds.width, frame.width * 0.72, accuracy: 0.5)
                if let directory = ProcessInfo.processInfo.environment["EBB_LANDING_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let name = (titlebar ? "meter-" : "welcome-progress-") + (scheme == .dark ? "dark" : "light") + ".png"
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                        .write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
                }
                let stripes = try XCTUnwrap(fill.sublayers?.first)
                meter.update(fraction: 0.8, moving: true)
                XCTAssertNotNil(stripes.animation(forKey: "flow"))
                meter.update(fraction: 0.85, moving: false)
                XCTAssertNil(stripes.animationKeys())
                XCTAssertNil(fill.animationKeys())
                meter.update(fraction: nil, moving: true)
                XCTAssertLessThan(fill.bounds.width, frame.width / 2)
                XCTAssertNotNil(fill.animation(forKey: "sweep"))
                meter.update(fraction: 0.26, moving: true)
                XCTAssertNil(fill.animation(forKey: "sweep"))
                XCTAssertEqual(fill.frame.minX, 0, accuracy: 0.5)
                meter.update(fraction: nil, moving: true)
                window.contentView = nil
                XCTAssertNil(fill.animationKeys())
                XCTAssertNil(stripes.animationKeys())
            }
        }
    }
}
