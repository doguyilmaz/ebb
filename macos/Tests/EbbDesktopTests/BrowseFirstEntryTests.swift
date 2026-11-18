import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class BrowseFirstEntryTests: XCTestCase {
    private let root = "/scan/slow"

    private func fixture() throws -> EbbStore {
        let store = try OverviewFixture.store()
        store.status = Status(version: "1.0.0", scan: .init(running: false),
                              last: Meta(id: "owned", time: "2026-11-15T12:00:00Z", root: root, scanned: 100, files: 1),
                              defaultRoot: root, fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DesktopURLProtocol.self]
        store.connection = .ready(try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "owned-fixture", session: URLSession(configuration: config)))
        store.engineCapabilities = ["directory-list-v1"]
        return store
    }

    func testFirstBrowseKeepsItsWorkspaceWhileTheSavedFolderLoads() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdDetail("tree")
        let store = try fixture()
        let suite = "ebb.browse-first-entry." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(ExplorerMode.sunburst.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults), size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        try render(host, stage: "storage")
        let storageEdges = try workspaceEdges(in: host)

        store.section = .explore
        host.layoutSubtreeIfNeeded()
        let entering = try read(host, stage: "entered")
        XCTAssertEqual(try workspaceEdges(in: host), storageEdges)
        let readTask = Task { await store.load() }
        await DesktopTransport.shared.waitUntilHeld()
        XCTAssertTrue(store.loading)
        host.layoutSubtreeIfNeeded()
        let loading: [String: CGRect]
        do { loading = try read(host, stage: "loading") }
        catch {
            await DesktopTransport.shared.release()
            await readTask.value
            throw error
        }
        let listWhileLoading = AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.last
        let viewport = listWhileLoading.map { $0.convert($0.bounds, to: host) }
        await DesktopTransport.shared.release()
        await readTask.value
        host.layoutSubtreeIfNeeded()
        let ready = try read(host, stage: "ready")
        XCTAssertEqual(try workspaceEdges(in: host), storageEdges)
        XCTAssertEqual(store.slice?.path, root)
        XCTAssertFalse(store.loading)
        XCTAssertNil(entering["No scan yet"])
        XCTAssertNotNil(entering["Reading folder"])
        XCTAssertNotNil(loading["Reading folder"])
        XCTAssertNil(ready["Reading folder"])
        let scroll = try XCTUnwrap(listWhileLoading, "Contents must be mounted while the graph is loading")
        XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === scroll })
        XCTAssertEqual(scroll.convert(scroll.bounds, to: host), viewport)
        for label in ["slow", "Rings", "Contents", "Folder details"] {
            let loaded = try XCTUnwrap(ready[label], label)
            for words in [entering, loading] {
                let waiting = try XCTUnwrap(words[label], label)
                XCTAssertEqual(waiting.minX, loaded.minX, accuracy: 1, label)
                XCTAssertEqual(waiting.minY, loaded.minY, accuracy: 1, label)
            }
        }
        await store.stop()
    }

    func testTheFirstFolderFailureKeepsItsLocationAndCanBeRetried() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.failTree(true)
        let store = try fixture()
        store.section = .explore
        let requested = root + "/Archive"
        await store.openFolder(requested)
        XCTAssertEqual(store.browsePath, requested)
        XCTAssertEqual(store.exploreState.folderFailure?.path, requested)
        XCTAssertNil(store.error)
        XCTAssertNil(store.slice)

        await DesktopTransport.shared.failTree(false)
        await store.openFolder(requested)
        XCTAssertNil(store.exploreState.folderFailure)
        XCTAssertEqual(store.slice?.path, requested)
        XCTAssertEqual(store.browsePath, requested)
        await store.stop()
    }

    private func workspaceEdges(in host: NSView) throws -> [CGFloat] {
        try [107.0, 631.0, 700.0].map { y in
            try RenderedViewPixels.firstInkRow(in: host, topRect: CGRect(x: 430, y: y, width: 30, height: 14), contrast: 0.03)
        }
    }

    private func read(_ host: NSView, stage: String) throws -> [String: CGRect] {
        try render(host, stage: stage)
        let head = CGRect(x: 88, y: 0, width: 1112, height: 114)
        let pane = CGRect(x: 88, y: 114, width: 1112, height: 590)
        let header = try RenderedViewText.frames(in: host, labels: ["slow", "Rings"], region: head)
        let content = try RenderedViewText.frames(in: host, labels: ["Contents", "Folder details", "Reading folder", "No scan yet"], region: pane)
        return header.merging(content) { first, _ in first }
    }

    private func render(_ host: NSView, stage: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_BROWSE_ENTRY_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent(stage + ".png"))
    }
}
