import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ExploreFolderListLayoutTests: XCTestCase {
    func testContentsRemembersEachFolderViewportAndStartsNewFoldersAtTheTop() async throws {
        let store = try OverviewFixture.store()
        let parent = "/SampleDisk", child = "/SampleDisk/Work"
        func folder(_ path: String) throws -> DiskSlice {
            let entries = (0..<28).map { ["id": $0 + 1, "name": "File \($0 + 1).bin", "kind": 1, "alloc": 1000, "unique": 1000, "files": 1] as [String: Any] }
            let node: [String: Any] = ["id": 0, "name": path, "kind": 0, "alloc": 28000, "unique": 28000, "files": 28, "children": entries]
            return try JSONDecoder().decode(DiskSlice.self, from: JSONSerialization.data(withJSONObject: ["path": path, "root": node]))
        }
        let parentTree = try folder(parent), childTree = try folder(child)
        store.slice = parentTree
        store.selectedPaths = [parent + "/File 1.bin"]
        let (host, window) = AppLibraryFixture.mount(ScrollHarness(store: store), size: CGSize(width: 410, height: 490))
        defer { window.contentView = nil }

        func settle() async {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            host.layoutSubtreeIfNeeded()
        }
        func scroll() throws -> NSScrollView {
            try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? NSScrollView }.first)
        }
        await settle()
        let contents = try scroll()
        let clip = contents.contentView
        XCTAssertGreaterThan(try XCTUnwrap(contents.documentView).bounds.height, clip.bounds.height + 420)
        clip.scroll(to: CGPoint(x: 0, y: 370)); contents.reflectScrolledClipView(clip)
        XCTAssertEqual(clip.bounds.minY, 370, accuracy: 1)

        store.exploreState.folderOrder = .name
        await settle()
        XCTAssertTrue(try scroll() === contents)
        XCTAssertEqual(clip.bounds.minY, 0, accuracy: 1, "A new ordering starts with its first match")
        clip.scroll(to: CGPoint(x: 0, y: 240)); contents.reflectScrolledClipView(clip)
        store.exploreState.folderOrder = .largest
        await settle()
        XCTAssertEqual(clip.bounds.minY, 370, accuracy: 1, "The earlier ordering keeps its viewport")
        store.exploreState.folderOrder = .name
        await settle()
        XCTAssertEqual(clip.bounds.minY, 240, accuracy: 1)
        store.exploreState.folderOrder = .largest
        await settle()
        XCTAssertEqual(clip.bounds.minY, 370, accuracy: 1)

        store.exploreState.filter = "File 2"
        await settle()
        XCTAssertTrue(try scroll() === contents)
        XCTAssertEqual(clip.bounds.minY, 0, accuracy: 1, "Start each filter at its first result")
        clip.scroll(to: CGPoint(x: 0, y: 155)); contents.reflectScrolledClipView(clip)
        store.exploreState.filter = "No matching filename"
        await settle()
        XCTAssertEqual(clip.bounds.minY, 0, accuracy: 1)
        store.exploreState.filter = ""
        await settle()
        XCTAssertEqual(clip.bounds.minY, 370, accuracy: 1, "Filtering should preserve the full list's viewport")

        store.slice = childTree
        await settle()
        XCTAssertTrue(try scroll() === contents, "Reuse the same viewport across folder navigation")
        XCTAssertEqual(clip.bounds.minY, 0, accuracy: 1, "A new folder starts at its first row")
        clip.scroll(to: CGPoint(x: 0, y: 185)); contents.reflectScrolledClipView(clip)

        store.slice = parentTree
        await settle()
        XCTAssertEqual(clip.bounds.minY, 370, accuracy: 1, "Returning to a folder restores its viewport")
        XCTAssertEqual(store.selectedPaths, [parent + "/File 1.bin"])

        store.slice = childTree
        await settle()
        XCTAssertEqual(clip.bounds.minY, 185, accuracy: 1, "Sibling viewports are independent")

        store.expandedChart = .explorer
        await settle()
        XCTAssertFalse(SourcesFixture.views(host).contains { $0 === contents })
        store.expandedChart = nil
        await settle()
        let restored = try scroll()
        XCTAssertEqual(restored.contentView.bounds.minY, 185, accuracy: 1, "An unmounted Contents pane remembers the current folder")
    }

    private struct ScrollHarness: View {
        @ObservedObject var store: EbbStore
        var body: some View {
            if store.expandedChart == nil {
                ExploreFolderList(store: store, state: store.exploreState, root: store.slice?.root, unique: false, age: false,
                    now: 1_800_000_000, open: { _ in })
            } else {
                Color.clear
            }
        }
    }

    func testChartSideListKeepsNamesValuesSelectionAndSummariesInBothAppearances() throws {
        let root = try DiskMapRefinementFixture.configuration().root
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let store = try OverviewFixture.store(); store.path = "/SampleDisk"
            store.selectedPaths = ["/SampleDisk/Work"]
            let host = NSHostingView(rootView: ExploreFolderList(store: store, state: store.exploreState, root: root, unique: false, age: false, now: 1_800_000_000, open: { _ in }).frame(width: 370, height: 566).environment(\.colorScheme, scheme).background(EbbTheme.paper))
            host.frame.size = CGSize(width: 370, height: 566)
            let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
            defer { window.contentView = nil }; host.layoutSubtreeIfNeeded()
            let scroll = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? NSScrollView }.first)
            XCTAssertEqual(scroll.verticalScroller?.controlSize, .small); XCTAssertEqual(scroll.scrollerStyle, .overlay)
            let labels = ["Contents", "Shared.dat", "Work", "2 small files", "Browse contents", "Open file list", "5 map entries"]
            let words = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(words[label], label) }
            XCTAssertEqual(store.selectedPaths, ["/SampleDisk/Work"])
            if let directory = ProcessInfo.processInfo.environment["EBB_LANDING_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("explore-contents-\(name).png"))
            }
        }
    }

    func testNoMapMatchesKeepTheSameViewportAndShowAFileListSearch() async throws {
        let root = try DiskMapRefinementFixture.configuration().root
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let store = try OverviewFixture.store(); store.path = "/SampleDisk"
            store.selectedPaths = ["/SampleDisk/Shared.dat"]
            let (host, window) = AppLibraryFixture.mount(ExploreFolderList(store: store, state: store.exploreState, root: root,
                unique: false, age: false, now: 1_800_000_000, open: { _ in }).environment(\.colorScheme, scheme)
                .background(EbbTheme.paper), size: CGSize(width: 360, height: 440))
            defer { window.contentView = nil }
            window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua)
            host.layoutSubtreeIfNeeded()
            let scroll = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? NSScrollView }.first)
            let viewport = scroll.convert(scroll.bounds, to: host)
            let ready = try RenderedViewText.frames(in: host, labels: ["Open file list"])
            let open = try XCTUnwrap(ready["Open file list"])

            store.exploreState.filter = "Q3 Board Deck — FINAL (revised) v12"
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            host.layoutSubtreeIfNeeded()
            XCTAssertTrue(SourcesFixture.views(host).contains { $0 === scroll })
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), viewport)
            XCTAssertEqual(store.selectedPaths, ["/SampleDisk/Shared.dat"])
            let labels = ["No matches on this map", "of 5 map entries", "Search file list"]
            let filtered = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(filtered[label], label) }
            XCTAssertEqual(try XCTUnwrap(filtered["Search file list"]).midY, open.midY, accuracy: 2)
            if let directory = ProcessInfo.processInfo.environment["EBB_LANDING_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("contents-filter-\(name).png"))
            }
        }
    }
}
