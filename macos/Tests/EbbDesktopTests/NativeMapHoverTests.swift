import AppKit
import QuartzCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class NativeMapHoverTests: XCTestCase {
    func testAThinFocusedTileGetsAReadoutWithoutChangingEitherHitTarget() throws {
        let folders = (1...30).map { "Production \($0) · İzmir 東京" }
        let slice = try DenseDiskMapFixture.slice(folders: folders)
        let root = try XCTUnwrap(slice.root)
        for (mode, appearance) in [(ExplorerMode.treemap, NSAppearance.Name.aqua), (.icicle, .darkAqua)] {
            let map = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 660, height: 470))
            let window = NSWindow(contentRect: map.bounds, styleMask: .borderless, backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: appearance)
            window.contentView = map
            defer { window.contentView = nil; map.detach() }
            let configuration = DiskMapConfiguration(root: root, base: slice.path, mode: mode, unique: false,
                age: false, now: 0, canGoUp: false, reduceMotion: true)
            map.configure(configuration)
            map.layoutSubtreeIfNeeded()
            let narrowTiles = map.regions.indices.filter { index in
                let rect = map.regions[index].shapeBounds
                return map.regionLayers[index].nameText?.isHidden != false &&
                    map.region(at: CGPoint(x: rect.midX, y: rect.midY)) == index
            }.sorted { map.regions[$0].shapeBounds.minY < map.regions[$1].shapeBounds.minY }
            let first = try XCTUnwrap(narrowTiles.first), last = try XCTUnwrap(narrowTiles.last)
            XCTAssertNotEqual(first, last)
            XCTAssertNil(map.focusLabel)
            let builds = map.geometryBuilds
            let selection: FilePathSet = [slice.path + "/Keep this"]
            map.cleanupSelection = Binding(get: { selection }, set: { _ in XCTFail("Focus cannot change selection") })

            map.highlight(first, animated: false, controlsCursor: false)
            let label = try XCTUnwrap(map.focusLabel)
            for index in [first, last, first] {
                let region = map.regions[index], tile = region.shapeBounds
                map.highlight(index, animated: false, controlsCursor: false)
                XCTAssertTrue(map.focusLabel === label)
                XCTAssertFalse(label.isHidden)
                XCTAssertEqual(label.name.stringValue, region.part.node.mapTitle)
                XCTAssertEqual(label.size.stringValue, DiskFormat.bytes(region.part.node.alloc))
                XCTAssertTrue(map.bounds.contains(label.frame))
                XCTAssertFalse(label.frame.intersects(tile))
                XCTAssertNil(label.hitTest(CGPoint(x: label.frame.midX, y: label.frame.midY)))
                let coveredPoint = CGPoint(x: label.frame.midX, y: label.frame.midY)
                let underlying = map.regions.indices.reversed().first { map.regions[$0].contains(coveredPoint) }
                XCTAssertEqual(map.region(at: coveredPoint), underlying)
                let frame = label.frame
                for _ in 0..<200 { map.highlight(index, animated: false, controlsCursor: false) }
                XCTAssertEqual(label.frame, frame)
                XCTAssertEqual(map.geometryBuilds, builds)
            }
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_FOCUS_LABEL_DIR"] {
                let render = { (name: String) in
                    let bitmap = try XCTUnwrap(map.bitmapImageRepForCachingDisplay(in: map.bounds))
                    map.cacheDisplay(in: map.bounds, to: bitmap)
                    let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                    try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("\(mode.rawValue)-\(name).png"))
                }
                try render("readout")
                label.isHidden = true
                try render("outline")
            }

            map.highlight(nil, animated: false, controlsCursor: false)
            XCTAssertTrue(label.isHidden)
            map.highlight(first, animated: false, controlsCursor: false)
            map.setInteractive(false)
            XCTAssertTrue(label.isHidden)
        }
    }

    func testEnteringRegionUpdatesTheMapAndCaptionWithoutWaitingForAnotherMove() throws {
        let slice = try DiskMapHoverTestFixture.slice(), root = try XCTUnwrap(slice.root)
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let state = DiskMapHoverState()
            state.configure(slice)
            let configuration = DiskMapConfiguration(root: root, base: slice.path, mode: mode, unique: false,
                age: false, now: 0, canGoUp: false, reduceMotion: true)
            let map = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            let window = NSWindow(contentRect: map.bounds, styleMask: .borderless, backing: .buffered, defer: false)
            window.contentView = map
            let caption = DiskMapCaptionView()
            defer { caption.detach(); map.detach(); window.contentView = nil }
            map.configure(configuration); map.connectHover(state); map.layoutSubtreeIfNeeded()
            caption.configure(configuration, state: state, enabled: true)
            let index = try XCTUnwrap(map.regions.firstIndex { $0.part.path == "/SampleDisk/Shared.dat" })
            let rect = map.regions[index].shapeBounds
            // A Rings sector's bounding-box center can fall in the empty hole.
            var inside: CGPoint?
            search: for x in 1..<16 {
                let pointX = rect.minX + CGFloat(x) * rect.width / 16
                for y in 1..<16 {
                    let pointY = rect.minY + CGFloat(y) * rect.height / 16
                    let point = CGPoint(x: pointX, y: pointY)
                    if map.region(at: point) == index {
                        inside = point
                        break search
                    }
                }
            }
            let location = map.convert(try XCTUnwrap(inside), to: nil)
            let entry = try XCTUnwrap(NSEvent.enterExitEvent(with: .mouseEntered, location: location,
                modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
                eventNumber: 0, trackingNumber: 0, userData: nil))
            let geometryBefore = map.geometryBuilds

            map.mouseEntered(with: entry)

            XCTAssertEqual(map.hovered, index, mode.title)
            XCTAssertEqual(caption.title.stringValue, "Shared.dat", mode.title)
            XCTAssertEqual(map.geometryBuilds, geometryBefore)
            map.mouseExited(with: entry)
            XCTAssertNil(state.current)
        }
    }

    func testContentsKeyboardFocusSurvivesPointerExitAndKeepsReviewSelectionIndependent() throws {
        let slice = try DiskMapHoverTestFixture.slice(), root = try XCTUnwrap(slice.root)
        let node = try XCTUnwrap(root.children?.first { $0.name == "Work" })
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let state = DiskMapHoverState(); state.configure(slice)
            let context = try XCTUnwrap(state.contextID(root: root, base: slice.path))
            let map = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            let configuration = DiskMapConfiguration(root: root, base: slice.path, mode: mode, unique: false,
                age: false, now: 0, canGoUp: false, reduceMotion: false)
            map.configure(configuration); map.connectHover(state); map.layoutSubtreeIfNeeded()
            let caption = DiskMapCaptionView()
            caption.configure(configuration, state: state, enabled: true)
            let row = DiskMapRowHighlightView()
            let item = DiskMapHoverItem(node: node, path: "/SampleDisk/Work")
            let index = try XCTUnwrap(map.hoverIndices[item])
            let other = try XCTUnwrap(map.regions.firstIndex { $0.part.path == "/SampleDisk/Shared.dat" })
            let builds = map.geometryBuilds
            defer { row.detach(); caption.detach(); map.detach() }
            map.open = { _ in XCTFail("Focus must not navigate") }
            map.cleanupSelection = Binding(get: { [] }, set: { _ in XCTFail("Focus must not change cleanup selection") })

            map.highlight(other, animated: false, controlsCursor: false)
            row.configure(item: item, state: state, context: context, selected: false, color: .systemBlue,
                          enabled: true, keyboardFocused: true)
            XCTAssertTrue(row.linkedHighlight)
            XCTAssertEqual(map.hovered, index)
            XCTAssertEqual(caption.title.stringValue, "Work")
            XCTAssertTrue(map.regionLayers.allSatisfy { $0.animation(forKey: "opacity") == nil })
            map.highlight(nil, controlsCursor: false) // A late pointer exit from the chart.
            XCTAssertEqual(map.hovered, index)

            map.highlight(other, controlsCursor: false)
            XCTAssertEqual(caption.title.stringValue, "Shared.dat")
            map.highlight(nil, controlsCursor: false)
            XCTAssertEqual(map.hovered, index)
            XCTAssertEqual(caption.title.stringValue, "Work")

            row.beginHover(); row.endHover()
            XCTAssertEqual(map.hovered, index)
            row.configure(item: item, state: state, context: context, selected: false, color: .systemBlue,
                          enabled: true, keyboardFocused: false)
            XCTAssertNil(state.current)
            XCTAssertNil(map.hovered)
            XCTAssertEqual(map.geometryBuilds, builds)
        }
    }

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
            XCTAssertEqual(reused.animation(forKey: "folderPath") != nil, mode == .sunburst)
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
            map.cleanupSelection = Binding(get: { [] }, set: { actions.append(contentsOf: $0.sortedPaths()) })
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

    func testChangingMapModeClearsThePreviousChartFocusAndRetainsContentsFocus() throws {
        let slice = try DiskMapHoverTestFixture.slice(), root = try XCTUnwrap(slice.root)
        let work = try XCTUnwrap(root.children?.first { $0.name == "Work" })
        let item = DiskMapHoverItem(node: work, path: "/SampleDisk/Work")
        let state = DiskMapHoverState()
        state.configure(slice)
        let context = try XCTUnwrap(state.contextID(root: root, base: slice.path))
        let map = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        let row = DiskMapRowHighlightView()
        defer { row.detach(); map.detach() }
        func display(_ mode: ExplorerMode) {
            map.configure(.init(root: root, base: slice.path, mode: mode, unique: false, age: false,
                                now: 0, canGoUp: false, reduceMotion: true))
            map.connectHover(state)
            map.layoutSubtreeIfNeeded()
        }

        display(.treemap)
        let index = try XCTUnwrap(map.hoverIndices[item])
        // Returning to the parent can highlight its former child even with
        // the pointer in the toolbar. Switching modes invalidates that hover.
        map.highlight(index, animated: false, controlsCursor: false)
        XCTAssertEqual(state.current?.lease.source, .chart)
        display(.icicle)
        XCTAssertNil(state.current)
        XCTAssertNil(map.hovered)

        row.configure(item: item, state: state, context: context, selected: false,
                      color: .systemBlue, enabled: true, keyboardFocused: true)
        display(.sunburst)
        XCTAssertEqual(state.current?.lease.source, .row)
        XCTAssertTrue(state.current?.fromKeyboard == true)
        XCTAssertEqual(map.hovered.map { map.regions[$0].part.hoverItem }, item)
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

    func testRingsReadoutKeepsItsNameAndValueAnchoredWhenHoverChanges() throws {
        let configuration = try DiskMapRefinementFixture.configuration()
        let map = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        map.configure(configuration); map.layoutSubtreeIfNeeded()
        let center = map.centerReadout
        let title = center.convert(center.title.frame, to: map)
        let value = center.convert(center.value.frame, to: map)
        let child = try XCTUnwrap(map.regions.firstIndex { $0.part.path == "/SampleDisk/Work/report.bin" })
        map.highlight(child, animated: false, controlsCursor: false)
        XCTAssertEqual(center.title.stringValue, "report.bin")
        XCTAssertFalse(center.detail.isHidden)
        XCTAssertEqual(center.convert(center.title.frame, to: map), title)
        XCTAssertEqual(center.convert(center.value.frame, to: map), value)
        map.highlight(nil, animated: false, controlsCursor: false)
        XCTAssertTrue(center.detail.isHidden)
        XCTAssertEqual(center.convert(center.title.frame, to: map), title)
        XCTAssertEqual(center.convert(center.value.frame, to: map), value)
    }

    func testHighlightDimsUnrelatedRingsAndOutlinesTheExactBlockOrColumn() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let configuration = try DenseDiskMapFixture.configuration(mode: mode)
            let map = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            map.configure(configuration); map.layoutSubtreeIfNeeded()
            let paths = ["/SampleDisk/Workspace-1", "/SampleDisk/Workspace-10", "/SampleDisk/Workspace-11"]
            var targets = try paths.map { path in try XCTUnwrap(map.regions.firstIndex { $0.part.path == path }) }
            targets.append(try XCTUnwrap(map.regions.lastIndex { $0.part.depth > 1 }))
            for index in targets.map(Optional.some) + [nil] {
                map.highlight(index, controlsCursor: false)
                for (layerIndex, layer) in map.regionLayers.enumerated() {
                    let path = map.regions[layerIndex].part.path
                    if mode == .sunburst {
                        let related = index.map { index in
                            let focus = map.regions[index].part.path
                            return path == focus || path.hasPrefix(focus + "/") || focus.hasPrefix(path + "/")
                        } ?? true
                        XCTAssertEqual(layer.opacity, related ? 1 : 0.4, path)
                    } else {
                        XCTAssertEqual(layer.opacity, 1, "\(mode) \(path)")
                        XCTAssertEqual(layer.lineWidth, index == layerIndex ? 2 : 0.6, accuracy: 0.001, "\(mode) \(path)")
                    }
                }
            }
        }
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
