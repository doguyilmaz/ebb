import AppKit
import QuartzCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class NativeMapHoverTests: XCTestCase {
    func testFolderNavigationRetiresThePreviousHoverFadeOnReusedLayers() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let configuration = try DiskMapRefinementFixture.configuration(mode: mode, reduceMotion: false)
            let folder = try XCTUnwrap(configuration.root.children?.first { $0.name == "Work" })
            let map = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            map.configure(configuration); map.layoutSubtreeIfNeeded()
            defer { map.detach() }
            let path = "/SampleDisk/Work/report.bin"
            let reused = try XCTUnwrap(map.renderingLayer(for: path))
            // Model the in-flight hover fade independently of an attached compositor.
            // Its old target must not carry into the newly selected folder.
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1; fade.toValue = 0.4; fade.duration = 0.12
            reused.opacity = 0.4; reused.add(fade, forKey: "opacity")
            XCTAssertNotNil(reused.animation(forKey: "opacity"))
            map.configure(.init(root: folder, base: "/SampleDisk/Work", mode: mode, unique: false, age: false, now: configuration.now, canGoUp: true, reduceMotion: false))
            map.layoutSubtreeIfNeeded()
            XCTAssertTrue(map.renderingLayer(for: path) === reused)
            XCTAssertEqual(reused.opacity, 1)
            XCTAssertNil(reused.animation(forKey: "opacity"), "An old hover fade must not dim the new folder in \(mode)")
            XCTAssertNotNil(reused.animation(forKey: "folderPath"), "Keep the intended folder transition")
            XCTAssertNil(map.hovered)
        }
    }
    func testRowsAndEachMapModeShareNativeHighlightWithoutChangingSelectionOrGeometry() throws {
        let slice = try DiskMapHoverTestFixture.slice(), root = try XCTUnwrap(slice.root)
        let work = try XCTUnwrap(root.children?.first { $0.name == "Work" })
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let state = DiskMapHoverState(); state.configure(slice)
            let context = try XCTUnwrap(state.contextID(root: root, base: slice.path))
            let map = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            map.configure(.init(root: root, base: slice.path, mode: mode, unique: false, age: false, now: 0, canGoUp: false, reduceMotion: true))
            map.connectHover(state); map.layoutSubtreeIfNeeded()
            let row = DiskMapRowHighlightView(frame: CGRect(x: 0, y: 0, width: 300, height: 72))
            row.configure(item: .init(node: work, path: "/SampleDisk/Work"), state: state, context: context, selected: false, color: .systemBlue, enabled: true)
            let index = try XCTUnwrap(map.regions.firstIndex { $0.part.path == "/SampleDisk/Work" })
            let child = try XCTUnwrap(map.regions.firstIndex { $0.part.path == "/SampleDisk/Work/report.bin" })
            var actions: [String] = []
            map.open = { actions.append($0) }
            map.cleanupSelection = Binding(get: { [] }, set: { actions.append(contentsOf: $0) })
            let builds = map.geometryBuilds, originalLayer = map.regionLayers[index]
            row.beginHover(); XCTAssertEqual(map.hovered, index); XCTAssertTrue(row.linkedHighlight)
            if mode == .sunburst { XCTAssertEqual(map.centerReadout.title.stringValue, "Work"); XCTAssertEqual(map.centerReadout.value.stringValue, DiskFormat.byteNumber(500)) }
            map.highlight(index, animated: false, controlsCursor: false); row.endHover()
            XCTAssertEqual(state.current?.lease.source, .chart); XCTAssertEqual(map.hovered, index)
            map.highlight(child, animated: false, controlsCursor: false); XCTAssertTrue(row.linkedHighlight)
            XCTAssertEqual(state.current?.part.path, "/SampleDisk/Work/report.bin")
            XCTAssertEqual(map.geometryBuilds, builds); XCTAssertTrue(map.regionLayers[index] === originalLayer)
            XCTAssertTrue(actions.isEmpty)
            map.setInteractive(false); XCTAssertNil(map.hoverBinding); XCTAssertNil(state.current)
            row.beginHover(); XCTAssertNil(map.hovered)
            map.setInteractive(true); map.connectHover(state); map.layoutSubtreeIfNeeded(); XCTAssertEqual(map.hovered, index)
            map.detach(); row.detach(); XCTAssertNil(state.current); XCTAssertEqual(state.retainedReceiverCount(), 0)
        }
    }
    func testNativeCenterIsAccessibleAndLeavesTheHoleAvailableForParentNavigation() throws {
        let configuration = try DiskMapRefinementFixture.configuration()
        let map = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        map.configure(configuration); map.layoutSubtreeIfNeeded()
        XCTAssertNil(map.centerReadout.hitTest(.zero))
        XCTAssertTrue((map.accessibilityChildren() ?? []).contains { ($0 as AnyObject) === map.centerReadout })
        XCTAssertTrue(map.centerReadout.accessibilityLabel()?.contains("SampleDisk") == true)
        let original = map.centerReadout
        for index in 0..<200 { map.highlight(index % map.regions.count, animated: false, controlsCursor: false) }
        XCTAssertTrue(map.centerReadout === original)
        XCTAssertEqual(map.geometryBuilds, 1)
        map.detach(); XCTAssertTrue(original.isHidden); XCTAssertEqual(original.value.stringValue, "")
    }
    func testUndrawnUniqueRowsDoNotHighlightAnotherSectorAndSummariesRemainVisualOnly() throws {
        let slice = try DiskMapHoverTestFixture.slice(), root = try XCTUnwrap(slice.root), state = DiskMapHoverState()
        state.configure(slice)
        let map = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        map.configure(.init(root: root, base: slice.path, mode: .sunburst, unique: true, age: false, now: 0, canGoUp: false, reduceMotion: true))
        map.connectHover(state); map.layoutSubtreeIfNeeded()
        let context = try XCTUnwrap(state.contextID(root: root, base: slice.path)), row = DiskMapRowHighlightView()
        let shared = try XCTUnwrap(root.children?.first { $0.name == "Shared.dat" })
        row.configure(item: .init(node: shared, path: "/SampleDisk/Shared.dat"), state: state, context: context, selected: false, color: .systemTeal, enabled: true)
        row.beginHover(); XCTAssertTrue(row.linkedHighlight); XCTAssertNil(map.hovered)
        XCTAssertTrue(map.regionLayers.allSatisfy { $0.opacity == 1 })
        var actions = 0
        map.open = { _ in actions += 1 }
        map.cleanupSelection = Binding(get: { [] }, set: { _ in actions += 1 })
        let summary = try XCTUnwrap(root.children?.first { $0.kind == 4 })
        row.configure(item: .init(node: summary, path: "/SampleDisk/2 small files"), state: state, context: context, selected: false, color: .secondaryLabelColor, enabled: true)
        row.beginHover(); XCTAssertEqual(map.hovered.flatMap { map.regions[$0].part.node.kind }, 4)
        XCTAssertEqual(actions, 0)
        row.detach(); map.detach(); XCTAssertEqual(state.retainedReceiverCount(), 0)
    }
}
