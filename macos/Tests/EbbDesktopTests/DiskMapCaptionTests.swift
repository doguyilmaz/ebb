import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DiskMapCaptionTests: XCTestCase {
    func testParentSlotNamesTheDestinationWithoutMovingTheReadout() throws {
        let slice = try DiskMapHoverTestFixture.slice(), root = try XCTUnwrap(slice.root)
        let state = DiskMapHoverState(); state.configure(slice)
        let windowSize = CGSize(width: 660, height: 40)
        for dark in [false, true] {
            var reference: CGRect?
            for parent in [nil, "/SampleDisk/Client Work", "/SampleDisk/" + String(repeating: "Archive 東京 ", count: 15)] as [String?] {
                let footer = ExplorerChartFooter(root: root, path: slice.path, mode: .icicle, unique: false,
                    age: true, now: 0, parent: parent, hover: state, open: { _ in })
                let (host, window) = AppLibraryFixture.mount(footer, size: windowSize,
                    appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
                defer { window.contentView = nil }
                let caption = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? DiskMapCaptionView }.first)
                let rect = caption.convert(caption.bounds, to: host)
                XCTAssertTrue(host.bounds.contains(rect))
                if let reference { XCTAssertEqual(rect, reference) }
                else { reference = rect }
                if parent == "/SampleDisk/Client Work" {
                    let text = try RenderedViewText.frames(in: host, labels: ["Client Work"])
                    XCTAssertNotNil(text["Client Work"], "The destination is visible before clicking the parent control")
                }
            }
        }
    }

    func testMountedCaptionFitsLongNamesWithoutMovingTheChart() throws {
        let longName = "Quarterly research archive — international projects and supporting documents.pdf"
        let slice = try JSONDecoder().decode(DiskSlice.self, from: JSONSerialization.data(withJSONObject: [
            "path": "/SampleDisk", "root": ["id": 0, "name": "SampleDisk", "kind": 0, "alloc": 1_000_000_000, "unique": 1_000_000_000, "files": 1,
                "children": [["id": 1, "name": longName, "kind": 1, "alloc": 1_000_000_000, "unique": 1_000_000_000, "files": 1]]]
        ]))
        let suite = "ebb.caption-layout." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            defaults.set(mode.rawValue, forKey: "explore.mode")
            for dark in [false, true] {
                for width in [1112.0, 1292.0] {
                    let store = try OverviewFixture.store(slice: slice); store.section = .explore; store.path = slice.path; store.slice = slice
                    let host = NSHostingView(rootView: ExploreView(store: store).frame(width: width, height: 704)
                        .defaultAppStorage(defaults).buttonStyle(EbbButtonStyle())
                        .environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper))
                    host.frame.size = CGSize(width: width, height: 704)
                    let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua); window.contentView = host
                    defer { window.contentView = nil }
                    host.layoutSubtreeIfNeeded()
                    let map = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? DiskMapNSView }.first)
                    let caption = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? DiskMapCaptionView }.first)
                    let mapFrame = map.convert(map.bounds, to: host), captionFrame = caption.convert(caption.bounds, to: host)
                    map.highlight(try XCTUnwrap(map.regions.firstIndex { $0.part.node.name == longName }), animated: false, controlsCursor: false)
                    host.layoutSubtreeIfNeeded()
                    XCTAssertEqual(caption.title.stringValue, longName)
                    XCTAssertEqual(caption.value.stringValue, DiskFormat.bytes(1_000_000_000))
                    XCTAssertEqual(map.convert(map.bounds, to: host), mapFrame)
                    XCTAssertEqual(caption.convert(caption.bounds, to: host), captionFrame)
                    XCTAssertTrue(host.bounds.contains(captionFrame))
                    XCTAssertGreaterThan(caption.title.frame.width, 200)
                    XCTAssertLessThanOrEqual(caption.title.frame.maxX + 12, caption.value.frame.minX)
                    XCTAssertLessThanOrEqual(caption.value.frame.maxX, caption.bounds.width)
                    if let directory = ProcessInfo.processInfo.environment["EBB_MAP_CAPTION_RENDER_DIR"] {
                        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("\(mode.rawValue)-\(Int(width))-\(dark ? "dark" : "light").png"))
                    }
                }
            }
        }
    }

    func testEveryChartAndItsRowsUpdateCaptionWithoutNavigationOrRebuilding() throws {
        let slice = try DiskMapHoverTestFixture.slice(), root = try XCTUnwrap(slice.root)
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let state = DiskMapHoverState(); state.configure(slice)
            let config = DiskMapConfiguration(root: root, base: slice.path, mode: mode, unique: false, age: false, now: 0, canGoUp: false, reduceMotion: true)
            let map = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            map.configure(config); map.connectHover(state); map.layoutSubtreeIfNeeded()
            let caption = DiskMapCaptionView(frame: CGRect(x: 0, y: 0, width: 400, height: 36))
            caption.configure(config, state: state, enabled: true)
            let originalFrame = caption.frame, builds = map.geometryBuilds
            var actions = 0
            map.open = { _ in actions += 1 }; map.inspect = { _ in actions += 1 }
            map.cleanupSelection = Binding(get: { [] }, set: { _ in actions += 1 })
            let child = try XCTUnwrap(map.regions.firstIndex { $0.part.path == "/SampleDisk/Work/report.bin" })
            map.highlight(child, animated: false, controlsCursor: false)
            XCTAssertEqual(caption.title.stringValue, "report.bin")
            XCTAssertTrue(caption.detail.stringValue.hasPrefix("Work · "))
            XCTAssertEqual(caption.value.stringValue, DiskFormat.bytes(500))
            XCTAssertEqual(caption.toolTip, "/SampleDisk/Work/report.bin")
            XCTAssertTrue(caption.accessibilityLabel()?.contains("report.bin") == true)
            XCTAssertNil(caption.hitTest(.zero))
            let row = DiskMapRowHighlightView()
            let shared = try XCTUnwrap(root.children?.first { $0.name == "Shared.dat" })
            row.configure(item: .init(node: shared, path: "/SampleDisk/Shared.dat"), state: state, context: state.contextID(root: root, base: slice.path), selected: false, color: .systemBlue, enabled: true)
            row.beginHover()
            XCTAssertEqual(caption.title.stringValue, "Shared.dat")
            XCTAssertEqual(caption.value.stringValue, DiskFormat.bytes(200))
            let unique = DiskMapConfiguration(root: root, base: slice.path, mode: mode, unique: true, age: false, now: 0, canGoUp: false, reduceMotion: true)
            caption.configure(unique, state: state, enabled: true)
            XCTAssertEqual(caption.value.stringValue, DiskFormat.bytes(0), "Unique mode must not repeat allocated size")
            XCTAssertTrue(caption.detail.stringValue.contains("No unique space to draw"))
            row.endHover()
            XCTAssertEqual(caption.title.stringValue, "Explore this folder")
            XCTAssertTrue(caption.value.stringValue.isEmpty)
            XCTAssertEqual(caption.frame, originalFrame)
            XCTAssertEqual(map.geometryBuilds, builds); XCTAssertEqual(actions, 0)
            caption.detach(); row.detach(); map.detach()
            XCTAssertEqual(state.retainedReceiverCount(), 0)
        }
    }

    func testAnEmptyContentsRowNamesItselfEvenAtTheScanRoot() throws {
        let root = try XCTUnwrap(DiskMapHoverTestFixture.slice().root)
        let empty = try XCTUnwrap(root.children?.first { $0.name == "Empty" })
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let config = DiskMapConfiguration(root: root, base: "/", mode: mode, unique: false, age: false, now: 0, canGoUp: false, reduceMotion: true)
            let state = DiskMapHoverState()
            state.configure(root: root, base: config.base)
            let caption = DiskMapCaptionView()
            let map = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            let row = DiskMapRowHighlightView()
            defer { row.detach(); map.detach(); caption.detach() }
            caption.configure(config, state: state, enabled: true)
            map.configure(config); map.connectHover(state); map.layoutSubtreeIfNeeded()
            let item = DiskMapHoverItem(node: empty, path: "/Empty")
            row.configure(item: item, state: state, context: state.contextID(root: root, base: config.base), selected: false, color: .secondaryLabelColor, enabled: true)
            map.highlight(0, animated: false)

            row.beginHover()
            XCTAssertEqual(state.current?.part.hoverItem, item)
            XCTAssertTrue(row.linkedHighlight)
            XCTAssertNil(map.hovered)
            XCTAssertEqual(caption.title.stringValue, "Empty")
            XCTAssertEqual(caption.detail.stringValue, "This Mac · No on-disk space to draw")
            XCTAssertEqual(caption.value.stringValue, DiskFormat.bytes(0))
            XCTAssertEqual(caption.toolTip, "/Empty")
            row.endHover()
            XCTAssertNil(state.current)
            XCTAssertEqual(caption.title.stringValue, "Explore this folder")
        }
    }

    func testMountedCaptionRendersTheFullAmountAndUnitAfterAZeroByteRow() throws {
        let slice = try DiskMapHoverTestFixture.slice(), root = try XCTUnwrap(slice.root)
        let empty = try XCTUnwrap(root.children?.first { $0.name == "Empty" })
        let work = try XCTUnwrap(root.children?.first { $0.name == "Work" })
        for dark in [false, true] {
            let state = DiskMapHoverState()
            state.configure(slice)
            let receiver = DiskMapHoverTestReceiver()
            let context = try XCTUnwrap(state.contextID(root: root, base: slice.path))
            let lease = try XCTUnwrap(state.register(owner: UUID(), context: context, source: .row, receiver: receiver))
            let footer = ExplorerChartFooter(root: root, path: slice.path, mode: .treemap, unique: false,
                age: false, now: 0, parent: nil, hover: state, open: { _ in })
            let (host, window) = AppLibraryFixture.mount(footer.background(EbbTheme.paper), size: CGSize(width: 620, height: 50),
                appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let caption = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? DiskMapCaptionView }.first)
            let frame = caption.convert(caption.bounds, to: host)
            state.focus(.init(node: empty, path: slice.path + "/Empty"), from: lease)
            host.layoutSubtreeIfNeeded()
            state.focus(.init(node: work, path: slice.path + "/Work"), from: lease)
            host.layoutSubtreeIfNeeded()
            let amount = DiskFormat.bytes(500)
            let rendered = try RenderedViewText.frames(in: host, labels: [amount], region: frame)
            XCTAssertNotNil(rendered[amount], "The full measure should be visible, including its unit")
            XCTAssertEqual(caption.convert(caption.bounds, to: host), frame)
        }
    }

    func testRetiredAndDisabledCaptionsDoNotRetainOrDisplayOldFocus() throws {
        weak var released: DiskMapCaptionView?
        try autoreleasepool {
            let slice = try DiskMapHoverTestFixture.slice(), root = try XCTUnwrap(slice.root)
            let state = DiskMapHoverState(); state.configure(slice)
            let config = DiskMapConfiguration(root: root, base: slice.path, mode: .treemap, unique: false, age: false, now: 0, canGoUp: false, reduceMotion: true)
            let map = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            map.configure(config); map.connectHover(state); map.layoutSubtreeIfNeeded()
            var caption: DiskMapCaptionView? = DiskMapCaptionView()
            released = caption
            caption?.configure(config, state: state, enabled: true)
            map.highlight(0, animated: false, controlsCursor: false)
            XCTAssertFalse(caption?.value.stringValue.isEmpty ?? true)
            caption?.configure(config, state: state, enabled: false)
            XCTAssertEqual(caption?.title.stringValue, "Explore this folder")
            map.highlight(1, animated: false, controlsCursor: false)
            XCTAssertTrue(caption?.value.stringValue.isEmpty ?? false)
            caption?.configure(config, state: state, enabled: true)
            state.configure(nil)
            XCTAssertTrue(caption?.value.stringValue.isEmpty ?? false)
            caption?.detach(); caption = nil
            map.detach(); XCTAssertEqual(state.retainedReceiverCount(), 0)
        }
        XCTAssertNil(released)
    }

    func testCaptionKeepsItsNativeLabelsWithinSmallAndWideBounds() throws {
        let slice = try DiskMapHoverTestFixture.slice(), root = try XCTUnwrap(slice.root)
        let state = DiskMapHoverState(); state.configure(slice)
        let config = DiskMapConfiguration(root: root, base: slice.path, mode: .icicle, unique: false, age: false, now: 0, canGoUp: false, reduceMotion: true)
        let caption = DiskMapCaptionView()
        caption.configure(config, state: state, enabled: true)
        for width in [0.0, 120.0, 400.0, 900.0] {
            caption.frame = CGRect(x: 0, y: 0, width: width, height: 36)
            caption.layoutSubtreeIfNeeded()
            for label in [caption.title, caption.detail, caption.value] {
                XCTAssertGreaterThanOrEqual(label.frame.minX, 0)
                XCTAssertLessThanOrEqual(label.frame.maxX, width)
                XCTAssertLessThanOrEqual(label.frame.maxY, 36)
            }
        }
        caption.detach()
    }
}
