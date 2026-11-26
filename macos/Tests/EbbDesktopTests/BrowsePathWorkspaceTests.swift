import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class BrowsePathWorkspaceTests: XCTestCase {
    func testFileDetailsKeepTheScrolledListAndCleanupDraftInTheWindow() async throws {
        await DesktopTransport.shared.reset()
        let store = try makeStore(root: "/scan")
        let fileNames = (0..<90).map { index in
            index == 47 ? "Studio — Đặng Thị Ngọc Hân — \(String(repeating: "版本", count: 23)) — final v12.bin" : "Delivery \(index).bin"
        }
        let files = fileNames.enumerated().map { index, name in
            let size = UInt64(200 - index)
            return FileItem(path: "/scan/" + name, name: name, kind: "file", alloc: size, bytes: size, files: 1, modified: 1)
        }
        await DesktopTransport.shared.listDirectory("/scan", items: files)
        let (host, window) = try mount(store, mode: .list, size: CGSize(width: 1200, height: 740), dark: true)
        defer { window.contentView = nil }
        await settle(host) { self.table(in: host)?.numberOfRows == files.count }
        let table = try XCTUnwrap(table(in: host))
        let scroll = try XCTUnwrap(table.enclosingScrollView)
        let frame = scroll.convert(scroll.bounds, to: host)
        let windowFrame = window.frame
        let chosen = files[47]
        store.selectedPaths = [chosen.path, files[63].path]
        table.scrollRowToVisible(47)
        table.selectRowIndexes(IndexSet(integer: 47), byExtendingSelection: false)
        XCTAssertTrue(window.makeFirstResponder(table))
        let offset = scroll.contentView.bounds.minY
        XCTAssertGreaterThan(offset, 500)

        await DesktopTransport.shared.holdOverviewRead("explain")
        XCTAssertEqual(table.keyHandler?(try key(in: window, code: 36, text: "\r")), true)
        XCTAssertEqual(store.exploreState.detailTarget?.path, chosen.path)
        await settle(host) { !table.isEnabled }
        XCTAssertFalse(table.isEnabled)
        XCTAssertEqual(table.keyHandler?(try key(in: window, code: 49, text: " ")), false)
        let loading = try RenderedViewText.frames(in: host, labels: ["Back to Browse", "Reading details"])
        let back = try XCTUnwrap(loading["Back to Browse"]).insetBy(dx: -9, dy: -3)
        let backWhileReading = try RenderedViewPixels.bytes(in: host, region: back)
        XCTAssertNotNil(loading["Reading details"])
        XCTAssertEqual(window.frame, windowFrame)

        await DesktopTransport.shared.waitUntilHeld()
        await DesktopTransport.shared.release()
        await settle(host) {
            (try? RenderedViewText.frames(in: host, labels: ["Copy location"]))?["Copy location"] != nil
        }
        let loaded = try RenderedViewText.frames(in: host,
            labels: ["Back to Browse", "Location", "Copy location", "Last modified", "Review 2 selected"])
        XCTAssertNotNil(loaded["Back to Browse"])
        XCTAssertTrue(try RenderedViewPixels.bytes(in: host, region: back) == backWhileReading,
                      "The Back label should retain its painted position when details arrive")
        for name in ["Location", "Copy location", "Last modified", "Review 2 selected"] {
            XCTAssertTrue(host.bounds.contains(try XCTUnwrap(loaded[name], name)))
        }
        let review = try XCTUnwrap(loaded["Review 2 selected"])
        let location = try XCTUnwrap(loaded["Copy location"])
        XCTAssertLessThan(abs(review.midY - location.midY), 170, "The review action should stay close to the recorded location.")

        let draft = try XCTUnwrap(BrowseDetailReview(store: store, path: chosen.path))
        await draft.open(in: store)
        let request = await DesktopTransport.shared.lastPlanRequest()
        XCTAssertEqual(request?.pathScanId, "owned")
        XCTAssertEqual(request?.paths, [chosen.path, files[63].path].sorted())
        XCTAssertEqual(store.exploreState.detailTarget?.path, chosen.path)
        try await store.discardReview(try XCTUnwrap(store.reviewPlan))
        XCTAssertNil(store.reviewPlan)
        XCTAssertEqual(store.exploreState.detailTarget?.path, chosen.path)
        host.layoutSubtreeIfNeeded()
        XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["Copy location"])["Copy location"])

        window.sendEvent(try key(in: window, code: 53, text: "\u{1b}"))
        await settle(host) { store.exploreState.detailTarget == nil && table.isEnabled && window.firstResponder === table }
        XCTAssertNil(store.exploreState.detailTarget)
        XCTAssertTrue(window.firstResponder === table)
        XCTAssertTrue(self.table(in: host) === table)
        XCTAssertTrue(table.isEnabled)
        XCTAssertEqual(table.selectedRow, 47)
        XCTAssertEqual(scroll.contentView.bounds.minY, offset, accuracy: 1)
        XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frame)
        XCTAssertEqual(window.frame, windowFrame)
        XCTAssertEqual(store.selectedPaths, [chosen.path, files[63].path])
        XCTAssertNil(store.reviewPlan)
        await store.stop()
    }

    func testDetailsCoverTheExpandedMapUntilDismissalOrConnectionChange() async throws {
        await DesktopTransport.shared.reset()
        let store = try makeStore(root: "/SampleDisk")
        store.slice = store.overviewSlice
        store.expandedChart = .explorer
        let (host, window) = try mount(store, mode: .sunburst, size: CGSize(width: 1380, height: 900), dark: false)
        defer { window.contentView = nil }
        let map = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DiskMapNSView }.first { $0.isInteractive })
        let frame = map.convert(map.bounds, to: host)
        let builds = map.geometryBuilds
        XCTAssertTrue(window.makeFirstResponder(map))
        let row = try XCTUnwrap(map.regions.indices.first)
        let branch = map.regions[row].part.hoverItem
        map.highlight(row, animated: false, controlsCursor: false)

        store.exploreState.detailTarget = PathDetailTarget(path: "/SampleDisk/Archive")
        await settle(host) { !map.isInteractive }
        XCTAssertFalse(map.isInteractive)
        XCTAssertEqual(store.expandedChart, .explorer)
        XCTAssertTrue(host.bounds.contains(try XCTUnwrap(RenderedViewText.frames(in: host, labels: ["Back to Browse"])["Back to Browse"])))
        window.sendEvent(try key(in: window, code: 53, text: "\u{1b}"))
        await settle(host) { store.exploreState.detailTarget == nil && map.isInteractive && map.hovered != nil }
        XCTAssertNil(store.exploreState.detailTarget)
        XCTAssertEqual(store.expandedChart, .explorer)
        XCTAssertEqual(map.convert(map.bounds, to: host), frame)
        XCTAssertEqual(map.geometryBuilds, builds)
        XCTAssertTrue(window.firstResponder === map)
        XCTAssertEqual(map.hovered.map { map.regions[$0].part.hoverItem }, branch)
        XCTAssertTrue(map.isInteractive)

        store.exploreState.detailTarget = PathDetailTarget(path: "/SampleDisk/Archive")
        host.layoutSubtreeIfNeeded()
        store.connection = .ready(try client())
        XCTAssertNil(store.exploreState.detailTarget)
        store.exploreState.detailTarget = PathDetailTarget(path: "/SampleDisk/Archive")
        store.section = .history
        XCTAssertNil(store.exploreState.detailTarget)
        await store.stop()
    }

    private func makeStore(root: String) throws -> EbbStore {
        let store = try OverviewFixture.store()
        store.status = Status(version: "1.0.0", scan: .init(running: false),
            last: Meta(id: "owned", time: "2026-11-15T12:00:00Z", root: root), defaultRoot: root,
            fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true)
        store.path = root
        store.connection = .ready(try client())
        store.engineCapabilities = ["directory-list-v1", "browse-review-scan-v1"]
        store.supportsReviewLifecycle = true
        store.section = .explore
        return store
    }

    private func client() throws -> EbbClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DesktopURLProtocol.self]
        return try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "owned-fixture",
                             session: URLSession(configuration: config))
    }

    private func mount(_ store: EbbStore, mode: ExplorerMode, size: CGSize, dark: Bool) throws -> (NSView, NSWindow) {
        let suite = "ebb.path-workspace." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(mode.rawValue, forKey: "explore.mode")
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
            size: size, appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
        store.workspaceWindow = window
        return (host, window)
    }

    private func table(in host: NSView) -> NativeFileTableView? {
        AppLibraryFixture.views(host).compactMap { $0 as? NativeFileTableView }.first
    }

    private func settle(_ host: NSView, until ready: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(3)
        repeat {
            host.layoutSubtreeIfNeeded()
            if ready() { return }
            try? await Task.sleep(for: .milliseconds(10))
        } while ContinuousClock.now < deadline
    }

    private func key(in window: NSWindow, code: UInt16, text: String) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text,
            isARepeat: false, keyCode: code))
    }
}
