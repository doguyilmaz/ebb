import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class BrowsePathWorkspaceTests: XCTestCase {

    func testCleanupReviewCarriesTheExactHighlightedFilesAcrossSortAndUncheck() async throws {
        await DesktopTransport.shared.reset()
        let store = try makeStore(root: "/scan")
        let names = ["caf\u{e9}.pdf", "cafe\u{301}.pdf"]
        let files = names.enumerated().map { index, name in
            FileItem(path: "/scan/" + name, name: name, kind: "file", alloc: UInt64(2 - index),
                     bytes: UInt64(2 - index), files: 1, modified: 1)
        }
        await DesktopTransport.shared.listDirectory("/scan", items: files)
        let (host, window) = try mount(store, mode: .list, size: .init(width: 1200, height: 740), dark: false)
        defer { window.contentView = nil }
        await settle(host) { self.table(in: host)?.numberOfRows == 2 }
        let table = try XCTUnwrap(table(in: host))
        let space = try key(in: window, code: 49, text: " ")
        table.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        XCTAssertEqual(table.keyHandler?(space), true)
        let originalDraft = try XCTUnwrap(WorkspaceSelectionReview(store: store, section: .explore))
        let size = try XCTUnwrap(table.tableColumns.first { $0.identifier.rawValue == "size" })
        let coordinator = try XCTUnwrap(table.delegate as? NativeFileTableCoordinator)
        coordinator.tableView(table, didClick: size)
        XCTAssertEqual(table.selectedRowIndexes, IndexSet(integer: 0))
        let hidden = BrowseSelectionVisibility().hidden(store.selectedPaths, among: [files[0]])
        XCTAssertEqual(hidden.sortedPaths().map { Array($0.utf8) }, [Array(files[1].path.utf8)])
        table.selectRowIndexes(IndexSet(integersIn: 0..<2), byExtendingSelection: false)
        XCTAssertEqual(table.keyHandler?(space), true)
        XCTAssertFalse(originalDraft.owns(in: store))
        let both = try XCTUnwrap(WorkspaceSelectionReview(store: store, section: .explore))
        await both.open(in: store)
        let firstRequest = await DesktopTransport.shared.lastPlanRequest()
        let pair = try XCTUnwrap(firstRequest)
        XCTAssertEqual(pair.pathScanId, "owned")
        XCTAssertEqual(pair.paths.map { Array($0.utf8) }, [files[1], files[0]].map { Array($0.path.utf8) })
        try await store.discardReview(try XCTUnwrap(store.reviewPlan))
        await settle(host) { table.isEnabled }
        // Select just the second spelling and remove it from the draft.
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        let single = try XCTUnwrap(table.contextMenuProvider?(0))
        XCTAssertEqual(single.items.last?.title, "Remove from cleanup")
        single.performActionForItem(at: single.items.count - 1)
        let remaining = try XCTUnwrap(WorkspaceSelectionReview(store: store, section: .explore))
        await remaining.open(in: store)
        let secondRequest = await DesktopTransport.shared.lastPlanRequest()
        XCTAssertEqual(secondRequest?.paths.map { Array($0.utf8) }, [Array(files[0].path.utf8)])
        await store.stop()
    }

    func testOpeningEquivalentNamesUsesTheChosenRowsRecordedEvidence() async throws {
        for saved in [false, true] {
            await DesktopTransport.shared.reset()
            let store = try makeStore(root: "/scan")
            let local = FileItem(path: "/scan/caf\u{e9}.pdf", name: "caf\u{e9}.pdf", kind: "file",
                                 alloc: 4096, bytes: 4096, files: 1, modified: 8)
            let cloud = FileItem(path: "/scan/cafe\u{301}.pdf", name: "cafe\u{301}.pdf", kind: "file",
                                 alloc: 0, bytes: 0, files: 1, modified: 9, onlineOnly: true)
            await DesktopTransport.shared.listDirectory("/scan", items: [local, cloud])
            if saved {
                store.exploreState.recordedDirectory = .init(scanID: "owned", client: ObjectIdentifier(try XCTUnwrap(store.client)))
            }
            let (host, window) = try mount(store, mode: .list, size: .init(width: 1200, height: 740), dark: saved)
            defer { window.contentView = nil }
            await settle(host) { self.table(in: host)?.numberOfRows == 2 }
            let table = try XCTUnwrap(table(in: host))
            if saved {
                let menu = try XCTUnwrap(table.contextMenuProvider?(1))
                menu.performActionForItem(at: 0)
            } else {
                table.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
                XCTAssertEqual(table.keyHandler?(try key(in: window, code: 36, text: "\r")), true)
            }
            let target = try XCTUnwrap(store.exploreState.detailTarget)
            XCTAssertEqual(Array(target.path.utf8), Array(cloud.path.utf8))
            XCTAssertEqual(target.recordedItem, cloud)
            await settle(host) {
                (try? RenderedViewText.frames(in: host, labels: ["Online only"]))?["Online only"] != nil
            }
            XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["Online only"])["Online only"])
            let reads = await DesktopTransport.shared.count("explain")
            XCTAssertEqual(reads, 0)
            await store.stop()
        }
    }

    func testOnlineOnlyRowGoesToDetailsWithoutReadingContentsOrResizingBrowse() async throws {
        await DesktopTransport.shared.reset()
        let store = try makeStore(root: "/scan")
        let missing = FileItem(path: "/scan/Cloud archive", name: "Cloud archive", kind: "dir", alloc: 8_388_608,
                               bytes: 0, files: 3, modified: 1, onlineOnly: true)
        let local = FileItem(path: "/scan/Local copy", name: "Local copy", kind: "file", alloc: 4096,
                             bytes: 4096, files: 1, modified: 1)
        await DesktopTransport.shared.listDirectory("/scan", items: [missing, local])
        let (host, window) = try mount(store, mode: .list, size: CGSize(width: 1200, height: 740), dark: true)
        defer { window.contentView = nil }
        await settle(host) { self.table(in: host)?.numberOfRows == 2 }
        let table = try XCTUnwrap(table(in: host))
        let scroll = try XCTUnwrap(table.enclosingScrollView)
        let frame = scroll.convert(scroll.bounds, to: host)
        let windowFrame = window.frame
        table.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        XCTAssertTrue(window.makeFirstResponder(table))
        store.selectedPaths = [local.path]

        XCTAssertEqual(table.keyHandler?(try key(in: window, code: 36, text: "\r")), true)
        XCTAssertEqual(store.exploreState.detailTarget?.path, missing.path)
        let expected = ["Online only", "Copy location"]
        await settle(host) {
            (try? RenderedViewText.frames(in: host, labels: expected))?.count == expected.count
        }
        XCTAssertEqual(try RenderedViewText.frames(in: host, labels: expected).count, expected.count)
        // The same path now has a different saved record. The detail pane must
        // replace the earlier availability evidence without opening the file.
        let updated = FileItem(path: missing.path, name: missing.name, kind: "dir", alloc: 4096,
                               bytes: 4096, files: 1, modified: 2)
        store.exploreState.detailTarget = PathDetailTarget(item: updated, recorded: true)
        let changed = ["Recorded details", "Online only"]
        await settle(host) {
            (try? RenderedViewText.frames(in: host, labels: changed))?[changed[0]] != nil
        }
        let labels = try RenderedViewText.frames(in: host, labels: changed)
        XCTAssertNotNil(labels[changed[0]])
        XCTAssertNil(labels[changed[1]])
        let detailReads = await DesktopTransport.shared.count("explain")
        let ageReads = await DesktopTransport.shared.count("ages")
        XCTAssertEqual(detailReads, 0)
        XCTAssertEqual(ageReads, 0)
        XCTAssertEqual(window.frame, windowFrame)
        XCTAssertEqual(store.selectedPaths, [local.path])

        window.sendEvent(try key(in: window, code: 53, text: "\u{1b}"))
        await settle(host) { store.exploreState.detailTarget == nil && window.firstResponder === table }
        XCTAssertTrue(self.table(in: host) === table)
        XCTAssertTrue(window.firstResponder === table)
        XCTAssertEqual(table.selectedRow, 1)
        XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frame)
        XCTAssertEqual(window.frame, windowFrame)
        XCTAssertEqual(store.selectedPaths, [local.path])
        await store.stop()
    }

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

        let draft = try XCTUnwrap(WorkspaceSelectionReview(store: store, detailPath: chosen.path))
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

    func testStorageFileDetailsReturnToTheSameMapInBothLayouts() async throws {
        let name = "Final-v12-" + String(repeating: "Đặng-東京-", count: 9) + ".bin"
        let path = "/SampleDisk/" + name
        let tree = """
        {"path":"/SampleDisk","root":{"id":0,"name":"SampleDisk","kind":0,"alloc":8192,"unique":8192,"files":2,"children":[
          {"id":1,"name":"\(name)","kind":1,"alloc":4096,"unique":4096,"files":1},
          {"id":2,"name":"Archive","kind":0,"alloc":4096,"unique":4096,"files":1}]}}
        """
        for (expanded, dark) in [(false, true), (true, false), (false, false), (true, true)] {
            await DesktopTransport.shared.reset()
            let store = try makeStore(root: "/SampleDisk", section: .overview)
            store.overviewSlice = try JSONDecoder().decode(DiskSlice.self, from: Data(tree.utf8))
            store.expandedChart = expanded ? .overviewMap : nil
            let size = expanded ? CGSize(width: 1380, height: 900) : CGSize(width: 1200, height: 740)
            let (host, window) = try mount(store, mode: .sunburst, size: size, dark: dark)
            defer { window.contentView = nil }
            let views = AppLibraryFixture.views(host)
            let map = try XCTUnwrap(views.compactMap { $0 as? DiskMapNSView }.first { $0.isInteractive })
            let chartFrame = map.convert(map.bounds, to: host)
            let windowFrame = window.frame
            let builds = map.geometryBuilds
            let source: NSView
            let selectedRegion = try XCTUnwrap(map.regions.firstIndex { $0.part.path == path })
            if expanded {
                source = map
                XCTAssertTrue(window.makeFirstResponder(source))
                map.highlight(selectedRegion, animated: false, controlsCursor: false)
                XCTAssertTrue(map.handleKey(try key(in: window, code: 36, text: "\r")))
            } else {
                let row = try XCTUnwrap(views.compactMap { $0 as? OverviewMapItemButton }.first { $0.part.path == path })
                source = row
                XCTAssertTrue(window.makeFirstResponder(source))
                row.performClick(nil)
            }

            XCTAssertEqual(store.section, .overview)
            XCTAssertEqual(store.exploreState.detailTarget?.path, path)
            XCTAssertNil(store.pendingFolderPath)
            await settle(host) {
                !map.isInteractive && (try? RenderedViewText.frames(in: host, labels: ["Copy location"]))?["Copy location"] != nil
            }
            XCTAssertFalse(map.isInteractive)
            if let row = source as? OverviewMapItemButton {
                XCTAssertFalse(row.isEnabled)
                XCTAssertFalse(window.firstResponder === row, "The disabled row must release keyboard focus while details are open")
            }
            let detail = try RenderedViewText.frames(in: host, labels: ["Back to Storage", "Copy location", "Add to cleanup"])
            for label in ["Back to Storage", "Copy location", "Add to cleanup"] {
                XCTAssertTrue(host.bounds.contains(try XCTUnwrap(detail[label], label)))
            }
            let treeReads = await DesktopTransport.shared.count("tree")
            XCTAssertEqual(treeReads, 0)

            window.sendEvent(try key(in: window, code: 53, text: "\u{1b}"))
            await settle(host) {
                store.exploreState.detailTarget == nil && map.isInteractive && window.firstResponder === source &&
                    (!expanded || map.hovered == selectedRegion)
            }
            XCTAssertNil(store.exploreState.detailTarget)
            XCTAssertTrue(window.firstResponder === source)
            XCTAssertTrue(map.isInteractive)
            XCTAssertEqual(map.convert(map.bounds, to: host), chartFrame)
            XCTAssertEqual(window.frame, windowFrame)
            XCTAssertEqual(map.geometryBuilds, builds)
            XCTAssertEqual(store.expandedChart, expanded ? .overviewMap : nil)
            if expanded { XCTAssertEqual(map.hovered, selectedRegion) }
            if let row = source as? OverviewMapItemButton {
                XCTAssertTrue(row.isEnabled)
                XCTAssertTrue(row === AppLibraryFixture.views(host).compactMap { $0 as? OverviewMapItemButton }.first { $0.part.path == path })
            }

            store.exploreState.detailTarget = PathDetailTarget(path: path)
            store.section = .explore
            XCTAssertNil(store.exploreState.detailTarget, "Explicitly switching sections should retire the open Storage detail")
            await store.stop()
        }
    }

    private func makeStore(root: String, section: SidebarSection = .explore) throws -> EbbStore {
        let store = try OverviewFixture.store()
        store.status = Status(version: "1.0.0", scan: .init(running: false),
            last: Meta(id: "owned", time: "2026-11-15T12:00:00Z", root: root), defaultRoot: root,
            fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true)
        store.path = root
        store.connection = .ready(try client())
        store.engineCapabilities = ["directory-list-v1", "browse-review-scan-v1"]
        store.supportsReviewLifecycle = true
        store.section = section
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
