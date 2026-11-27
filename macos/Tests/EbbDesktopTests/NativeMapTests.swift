import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class NativeMapTests: XCTestCase {
    private func configuration(mode: ExplorerMode = .sunburst, reduceMotion: Bool = true) throws -> DiskMapConfiguration {
        let json = #"{"id":0,"name":"scan","kind":0,"alloc":100,"unique":100,"files":2,"children":[{"id":1,"name":"Work","kind":0,"alloc":60,"unique":60,"files":1,"children":[{"id":3,"name":"file.bin","kind":1,"alloc":60,"unique":60,"files":1}]},{"id":2,"name":"Media","kind":0,"alloc":40,"unique":40,"files":1}]}"#
        return DiskMapConfiguration(root: try JSONDecoder().decode(DiskNode.self, from: Data(json.utf8)), base: "/scan", mode: mode, unique: false, age: false, now: 0, canGoUp: false, reduceMotion: reduceMotion)
    }

    func testHoverRetainsAllGeometryAndLayers() throws {
        let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        let config = try configuration()
        view.configure(config)
        view.layoutSubtreeIfNeeded()
        XCTAssertFalse(view.regions.isEmpty)
        let builds = view.geometryBuilds
        let shape = try XCTUnwrap(view.regions.first?.shape)
        for index in 0..<100 { view.highlight(index % view.regions.count) }
        view.configure(config)
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(view.geometryBuilds, builds)
        XCTAssertTrue(view.regions.first?.shape === shape)
        XCTAssertNil(view.layer?.animation(forKey: "folder"))
    }

    func testRefreshingTheSameFolderClearsAStaleHoverReadoutAndTooltip() throws {
        let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        let config = try configuration()
        view.configure(config)
        view.layoutSubtreeIfNeeded()
        var readout: DiskChartPart?
        view.hover = { readout = $0 }
        view.highlight(0)
        XCTAssertEqual(readout?.path, "/scan/Work")
        XCTAssertNotNil(view.toolTip)
        let json = #"{"id":0,"name":"scan","kind":0,"alloc":40,"unique":40,"files":1,"children":[{"id":2,"name":"Media","kind":0,"alloc":40,"unique":40,"files":1}]}"#
        let root = try JSONDecoder().decode(DiskNode.self, from: Data(json.utf8))
        view.configure(DiskMapConfiguration(root: root, base: config.base, mode: config.mode, unique: false, age: false, now: 0, canGoUp: false, reduceMotion: true))
        view.layoutSubtreeIfNeeded()
        XCTAssertNil(readout)
        XCTAssertNil(view.toolTip)
    }

    func testSunburstHoleDoesNotHitAnySectorAndEmptyBoundsAreSafe() throws {
        let config = try configuration()
        let regions = DiskMapGeometry.regions(config, size: CGSize(width: 800, height: 600))
        XCTAssertTrue(regions.allSatisfy { !$0.shape.contains(CGPoint(x: 400, y: 300)) })
        XCTAssertTrue(DiskMapGeometry.regions(config, size: CGSize(width: 1, height: 1)).isEmpty)
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let regions = DiskMapGeometry.regions(try configuration(mode: mode), size: CGSize(width: 800, height: 600))
            XCTAssertFalse(regions.isEmpty)
            XCTAssertTrue(regions.allSatisfy { !$0.shape.boundingBoxOfPath.isInfinite && !$0.shape.boundingBoxOfPath.isNull })
        }
    }

    func testAgeColorsFollowTheWindowAppearanceAfterCreation() throws {
        let light = try XCTUnwrap(NSAppearance(named: .aqua))
        let dark = try XCTUnwrap(NSAppearance(named: .darkAqua))
        let now = 1_800_000_000.0
        var recent: NSColor = .clear
        var old: NSColor = .clear
        dark.performAsCurrentDrawingAppearance {
            recent = EbbTheme.nativeAgeColor(modified: Int64(now), now: now)
            old = EbbTheme.nativeAgeColor(modified: Int64(now - 800 * 86_400), now: now)
        }
        func brightness(_ color: NSColor, in appearance: NSAppearance) -> CGFloat {
            var result: CGFloat = 0
            appearance.performAsCurrentDrawingAppearance {
                if let rgb = color.usingColorSpace(.sRGB) { result = (rgb.redComponent + rgb.greenComponent + rgb.blueComponent) / 3 }
            }
            return result
        }
        XCTAssertGreaterThan(brightness(recent, in: light), brightness(recent, in: dark) + 0.2)
        XCTAssertGreaterThan(brightness(recent, in: light), brightness(old, in: light))
        XCTAssertLessThan(brightness(recent, in: dark), brightness(old, in: dark))
    }

    func testEscapeRestoresThePaneWhileTheNativeMapOwnsKeyboardInput() throws {
        let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        view.configure(try configuration())
        view.layoutSubtreeIfNeeded()
        var restored = false
        view.escape = { restored = true }
        let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 53))
        view.keyDown(with: event)
        XCTAssertTrue(restored)
    }

    func testChartSpaceHonorsCleanupProtectionAcrossAllModes() throws {
        let json = #"{"id":0,"name":"scan","kind":0,"alloc":180,"unique":180,"files":4,"children":[{"id":1,"name":"Synced","kind":0,"alloc":60,"unique":60,"files":1,"cloudProtected":true},{"id":2,"name":"Local","kind":0,"alloc":40,"unique":40,"files":1},{"id":3,"name":"Parent","kind":0,"alloc":40,"unique":40,"files":1,"ruleProtection":"contains-rule"},{"id":4,"name":"Mounted","kind":0,"alloc":40,"unique":40,"files":1,"readOnlyVolume":true}]}"#
        let root = try JSONDecoder().decode(DiskNode.self, from: Data(json.utf8))
        let space = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, characters: " ", charactersIgnoringModifiers: " ",
            isARepeat: false, keyCode: 49))
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            var selection: Set<String> = ["/elsewhere/keep"]
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            view.cleanupSelection = Binding(get: { selection }, set: { selection = $0 })
            view.configure(DiskMapConfiguration(root: root, base: "/scan", mode: mode, unique: false, age: false, now: 0, canGoUp: false, reduceMotion: true))
            view.layoutSubtreeIfNeeded()
            view.highlight(try XCTUnwrap(view.regions.firstIndex { $0.part.path == "/scan/Synced" }))
            XCTAssertTrue(view.handleKey(space))
            XCTAssertEqual(selection, ["/elsewhere/keep"])
            selection.insert("/scan/Synced")
            XCTAssertTrue(view.handleKey(space))
            XCTAssertEqual(selection, ["/elsewhere/keep"])
            view.highlight(try XCTUnwrap(view.regions.firstIndex { $0.part.path == "/scan/Parent" }))
            XCTAssertTrue(view.handleKey(space))
            XCTAssertEqual(selection, ["/elsewhere/keep"])
            view.highlight(try XCTUnwrap(view.regions.firstIndex { $0.part.path == "/scan/Mounted" }))
            XCTAssertTrue(view.handleKey(space))
            XCTAssertEqual(selection, ["/elsewhere/keep"])
            view.highlight(try XCTUnwrap(view.regions.firstIndex { $0.part.path == "/scan/Local" }))
            XCTAssertTrue(view.handleKey(space))
            XCTAssertEqual(selection, ["/elsewhere/keep", "/scan/Local"])
        }
    }

    func testFolderDrillDownReusesNativeLayersInsteadOfCrossfadingTheWholeView() throws {
        let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        let config = try configuration(reduceMotion: false)
        view.configure(config)
        view.layoutSubtreeIfNeeded()
        let previous = try XCTUnwrap(view.renderingLayer(for: "/scan/Work/file.bin"))
        let child = try XCTUnwrap(config.root.children?.first)
        view.configure(DiskMapConfiguration(root: child, base: "/scan/Work", mode: .sunburst, unique: false, age: false, now: 0, canGoUp: true, reduceMotion: false))
        view.layoutSubtreeIfNeeded()
        XCTAssertTrue(view.renderingLayer(for: "/scan/Work/file.bin") === previous)
        XCTAssertNil(view.layer?.animation(forKey: "folder"))
        XCTAssertNotNil(previous.animation(forKey: "folderPath"))
    }

    func testChartLabelContrastChoosesReadableInkOnLightAndDarkFills() {
        XCTAssertEqual(DiskMapInk.color(on: NSColor(srgbRed: 0.36, green: 0.55, blue: 0.91, alpha: 1)), .black)
        XCTAssertEqual(DiskMapInk.color(on: NSColor(srgbRed: 0.1, green: 0.17, blue: 0.27, alpha: 1)), .white)
    }

    func testAccessibleRegionsCanOpenFolders() async throws {
        let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        view.configure(try configuration())
        view.layoutSubtreeIfNeeded()
        let element = try XCTUnwrap(view.accessibilityChildren()?.first as? DiskMapAccessibilityElement)
        XCTAssertTrue(element.isAccessibilityEnabled())
        let result: String = await withCheckedContinuation { continuation in
            view.open = { continuation.resume(returning: $0) }
            XCTAssertTrue(element.accessibilityPerformPress())
        }
        XCTAssertEqual(result, "/scan/Work")
    }

    func testLeavingEachMapModeReleasesItsViewAndCallbackOwner() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            weak var releasedView: DiskMapNSView?
            weak var releasedStore: EbbStore?
            let config = try configuration(mode: mode)
            autoreleasepool {
                let store = EbbStore()
                let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
                view.open = { store.path = $0 }
                view.inspect = { store.exploreState.detailTarget = PathDetailTarget(path: $0) }
                view.configure(config)
                view.layoutSubtreeIfNeeded()
                view.updateTrackingAreas()
                view.highlight(0)
                releasedView = view
                releasedStore = store
            }
            XCTAssertNil(releasedView, "Map view retained after leaving \(mode)")
            XCTAssertNil(releasedStore, "Map callbacks retained their owner after leaving \(mode)")
        }
    }
}
