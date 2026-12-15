import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class BrowseFirstEntryTests: XCTestCase {
    private let root = "/scan/slow"

    private func fixture(path: String? = nil) throws -> EbbStore {
        let root = path ?? self.root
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

    func testSidebarStartsOneVerifiedDirectoryReadBeforeTheTableMounts() async throws {
        await DesktopTransport.shared.reset()
        let store = try fixture()
        store.selectSidebarSection(.explore, browseMode: .list)
        let query = try XCTUnwrap(store.directoryQuery(mode: .list))
        await DesktopTransport.shared.waitUntilHeld()
        XCTAssertNil(store.exploreState.directory.response(for: query))
        let client = try XCTUnwrap(store.client)
        let mountedRead = Task { await store.exploreState.loadDirectory(client: client, query: query) }
        await DesktopTransport.shared.release()
        await mountedRead.value
        let count = await DesktopTransport.shared.count("directory")
        XCTAssertEqual(count, 1)
        XCTAssertEqual(store.exploreState.directory.response(for: query)?.path, root)
        XCTAssertNil(store.exploreState.directoryEntryRead)
        await store.stop()
    }

    func testSidebarDiscardsAnUnclaimedReadAndSkipsIneligibleLocations() async throws {
        await DesktopTransport.shared.reset()
        let store = try fixture()
        store.selectSidebarSection(.explore, browseMode: .list)
        let read = try XCTUnwrap(store.exploreState.directoryEntryRead)
        await DesktopTransport.shared.waitUntilHeld()
        store.section = .overview
        XCTAssertTrue(read.task.isCancelled)
        XCTAssertNil(store.exploreState.directoryEntryRead)
        await DesktopTransport.shared.release()
        _ = await read.task.result
        XCTAssertNil(store.exploreState.directory.latest)

        store.selectSidebarSection(.explore, browseMode: .sunburst)
        XCTAssertNil(store.exploreState.directoryEntryRead)
        store.section = .overview
        store.liveScan.savedLocationIssue = .changed(root)
        store.selectSidebarSection(.explore, browseMode: .list)
        XCTAssertNil(store.directoryQuery(mode: .list))
        XCTAssertNil(store.exploreState.directoryEntryRead)
        store.section = .overview
        store.liveScan.savedLocationIssue = nil
        store.exploreState.recordedDirectory = store.directoryScope
        store.selectSidebarSection(.explore, browseMode: .list)
        XCTAssertEqual(store.directoryQuery(mode: .list)?.source, .scanned)
        XCTAssertNil(store.exploreState.directoryEntryRead)
        let count = await DesktopTransport.shared.count("directory")
        XCTAssertEqual(count, 1)
        await store.stop()
    }

    func testFirstBrowseKeepsItsWorkspaceWhileTheSavedFolderLoads() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdDetail("tree")
        let store = try fixture()
        let suite = "ebb.browse-first-entry." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(ExplorerMode.sunburst.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults)
            .transaction { $0.disablesAnimations = true }, size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        try render(host, stage: "storage")
        let storageEdges = try workspaceEdges(in: host)
        // The heading occupies a fixed part of this 1200-point fixture.
        // Vision's word box can shift when the panel gains another label.
        let contentsHeading = CGRect(x: 810, y: 131, width: 90, height: 24)
        func headingPixels() throws -> Data {
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            return try RenderedViewPixels.bytes(in: bitmap, pointSize: host.bounds.size, topRect: contentsHeading)
        }

        store.section = .explore
        host.layoutSubtreeIfNeeded()
        let entering = try read(host, stage: "entered")
        _ = try RenderedViewPixels.firstInkRow(in: host, topRect: contentsHeading, contrast: 0.25)
        let enteredHeading = try headingPixels()
        XCTAssertEqual(try workspaceEdges(in: host), storageEdges)
        let readTask = Task { await store.load() }
        await DesktopTransport.shared.waitUntilHeld()
        XCTAssertTrue(store.loading)
        host.layoutSubtreeIfNeeded()
        let loading: [String: CGRect]
        let loadingHeading: Data
        do {
            loading = try read(host, stage: "loading")
            loadingHeading = try headingPixels()
        }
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
        let readyHeading = try headingPixels()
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
        XCTAssertEqual(enteredHeading, readyHeading, "Contents heading while entering")
        XCTAssertEqual(loadingHeading, readyHeading, "Contents heading during the held read")
        for words in [entering, loading, ready] { XCTAssertNotNil(words["Contents"]) }
        for label in ["slow", "Rings", "Folder details"] {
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

    func testFirstBrowseUsesTheSameRootMapWithoutAnotherReadOrLayout() async throws {
        await DesktopTransport.shared.reset()
        let store = try fixture(path: "/SampleDisk")
        store.overviewReads[.map] = .pending
        await store.load()
        let storage = try XCTUnwrap(store.overviewSlice)
        XCTAssertEqual(storage.path, store.status?.last?.root)
        XCTAssertEqual(store.overviewPhase(.map), .ready)
        XCTAssertNil(store.slice)
        let suite = "ebb.browse-storage-handoff." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(ExplorerMode.sunburst.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
            size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        let edges = try workspaceEdges(in: host)
        func map() -> DiskMapNSView? {
            AppLibraryFixture.views(host).compactMap { $0 as? DiskMapNSView }.first { !($0.superview is OverviewMapNSView) }
        }
        func waitForMap(root: DiskNode?) async throws -> DiskMapNSView? {
            let deadline = DispatchTime.now().uptimeNanoseconds + 1_000_000_000
            repeat {
                host.layoutSubtreeIfNeeded()
                if let current = map(), current.configuration?.root == root { return current }
                try await Task.sleep(nanoseconds: 10_000_000)
            } while DispatchTime.now().uptimeNanoseconds < deadline
            return nil
        }

        store.section = .explore
        let initialMap = try await waitForMap(root: storage.root)
        let entering = try XCTUnwrap(initialMap)
        XCTAssertEqual(entering.configuration?.base, storage.path)
        let builds = entering.geometryBuilds
        let bounds = entering.convert(entering.bounds, to: host)
        XCTAssertEqual(try workspaceEdges(in: host), edges)

        await store.load()
        host.layoutSubtreeIfNeeded()
        let reads = await DesktopTransport.shared.count("tree")
        XCTAssertEqual(reads, 1, "Storage and Browse use one tree response for the same saved root.")
        XCTAssertEqual(store.slice, storage)
        XCTAssertTrue(entering === map())
        XCTAssertEqual(entering.geometryBuilds, builds)
        XCTAssertEqual(entering.convert(entering.bounds, to: host), bounds)
        XCTAssertEqual(try workspaceEdges(in: host), edges)

        store.invalidateResults()
        XCTAssertTrue(store.browseChartIsStale)
        await store.load()
        let refreshedReads = await DesktopTransport.shared.count("tree")
        XCTAssertEqual(refreshedReads, 2, "An invalidated Storage response cannot satisfy a new scan's map read.")
        XCTAssertFalse(store.browseChartIsStale)
        await store.stop()
    }

    func testStorageResponseForAnotherPathCannotSupplyTheBrowseRoot() async throws {
        await DesktopTransport.shared.reset()
        let store = try fixture()
        store.overviewReads[.map] = .pending
        await DesktopTransport.shared.reportTree(at: "/different")
        await store.load()
        XCTAssertNotNil(store.overviewPhase(.map).error)

        await DesktopTransport.shared.reportTree(at: nil)
        store.section = .explore
        XCTAssertNil(store.browseChartSlice)
        await store.load()
        XCTAssertEqual(store.slice?.path, root)
        let reads = await DesktopTransport.shared.count("tree")
        XCTAssertEqual(reads, 2)
        await store.stop()
    }

    func testSharedStorageMapLinksContentsAndReadoutWhileAChildReadIsHeld() async throws {
        for (mode, appearance) in [(ExplorerMode.treemap, NSAppearance.Name.aqua), (.icicle, .darkAqua)] {
            await DesktopTransport.shared.reset()
            let store = try fixture(path: "/SampleDisk")
            await store.load()
            let storage = try XCTUnwrap(store.overviewSlice)
            let root = try XCTUnwrap(storage.root)
            let suite = "ebb.browse-linked-handoff." + UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defaults.set(mode.rawValue, forKey: "explore.mode")
            defer { defaults.removePersistentDomain(forName: suite) }
            let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
                size: WorkspaceWindowSizing.minimum, appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            store.section = .explore
            await store.load()
            let destination = storage.path + "/Projects"
            await DesktopTransport.shared.holdOverviewRead("tree")
            let loading = Task { await store.openFolder(destination) }
            await DesktopTransport.shared.waitUntilHeld()
            func browseMap() -> DiskMapNSView? {
                AppLibraryFixture.views(host).compactMap { $0 as? DiskMapNSView }
                    .first { !($0.superview is OverviewMapNSView) }
            }
            await waitForLayout(in: host) { browseMap()?.readyForInteraction == true }
            let check = Result {
                let map = try XCTUnwrap(browseMap())
                let caption = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DiskMapCaptionView }.first)
                let rows = AppLibraryFixture.views(host).compactMap { $0 as? DiskMapRowHighlightView }
                let projects = storage.path + "/Projects"
                let library = storage.path + "/Library"
                let projectRow = try XCTUnwrap(rows.first { $0.representedItem?.path == projects })
                let libraryRow = try XCTUnwrap(rows.first { $0.representedItem?.path == library })
                let tile = try XCTUnwrap(map.regions.firstIndex { $0.part.path == projects })
                let mapFrame = map.convert(map.bounds, to: host)
                let builds = map.geometryBuilds
                XCTAssertEqual(store.slice, storage)
                XCTAssertEqual(store.pendingFolderPath, destination)
                XCTAssertEqual(map.configuration?.root, root)
                map.highlight(tile, animated: false, controlsCursor: false)
                XCTAssertTrue(projectRow.linkedHighlight)
                XCTAssertEqual(caption.title.stringValue, "Projects")
                XCTAssertEqual(caption.toolTip, projects)
                try render(host, stage: "storage-handoff-" + mode.rawValue)
                libraryRow.beginHover()
                XCTAssertEqual(map.hovered.map { map.regions[$0].part.path }, library)
                XCTAssertEqual(caption.toolTip, library)
                XCTAssertEqual(map.convert(map.bounds, to: host), mapFrame)
                XCTAssertEqual(map.geometryBuilds, builds)
                XCTAssertTrue(store.selectedPaths.isEmpty)
                return (map, mapFrame, store.exploreState.mapHover.current?.lease)
            }
            await DesktopTransport.shared.release()
            await loading.value
            let (map, frame, oldLease) = try check.get()
            XCTAssertNotNil(oldLease)
            await waitForLayout(in: host) { map.configuration?.base == destination }
            XCTAssertTrue(map === browseMap())
            XCTAssertEqual(map.configuration?.base, destination)
            XCTAssertEqual(map.convert(map.bounds, to: host), frame)
            XCTAssertNil(store.exploreState.mapHover.contextID(root: root, base: storage.path))
            XCTAssertNil(store.exploreState.mapHover.current)
            await store.openFolder(storage.path)
            XCTAssertEqual(store.slice, storage)
            let reads = await DesktopTransport.shared.count("tree")
            XCTAssertEqual(reads, 1, "Only the child needed a new tree read.")
            await store.stop()
        }
    }

    func testRetainedStorageMapStaysScopedToTheSavedRoot() async throws {
        await DesktopTransport.shared.reset()
        let store = try fixture(path: "/SampleDisk")
        await store.load()
        let storage = try XCTUnwrap(store.overviewSlice)
        let child = storage.path + "/Projects"
        await store.openFolder(child)
        XCTAssertEqual(store.browsePath, child)
        XCTAssertNil(store.browseChartSlice, "A direct folder entry cannot show the Storage root as that folder.")
        let storageRoot = try XCTUnwrap(storage.root)
        XCTAssertNil(store.exploreState.mapHover.contextID(root: storageRoot, base: storage.path))

        store.section = .overview
        store.section = .explore
        XCTAssertEqual(store.browseChartSlice, storage)
        let context = try XCTUnwrap(store.exploreState.mapHover.contextID(root: storageRoot, base: storage.path))
        await DesktopTransport.shared.failTree(true)
        await store.openFolder(child)
        XCTAssertEqual(store.browsePath, storage.path)
        XCTAssertEqual(store.browseChartSlice, storage)
        XCTAssertEqual(store.exploreState.mapHover.contextID(root: storageRoot, base: storage.path), context)
        XCTAssertEqual(store.exploreState.folderFailure?.path, child)
        XCTAssertNil(store.slice)
        store.invalidateResults()
        XCTAssertNotNil(store.overviewSlice, "The earlier object can remain in memory after invalidation.")
        XCTAssertNil(store.browseChartSlice, "Invalidation must retire the Storage handoff.")
        XCTAssertNil(store.exploreState.mapHover.contextID(root: storageRoot, base: storage.path))
        await store.stop()
    }

    func testNewScanAtTheSameRootSuspendsThePreviousMapUntilTheDetailReadSucceeds() async throws {
        await DesktopTransport.shared.reset()
        let root = "/SampleDisk"
        let store = try fixture(path: root)
        let previous = try XCTUnwrap(store.overviewSlice)
        store.section = .explore
        store.path = root
        store.slice = previous
        let suite = "ebb.browse-scan-replacement." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(ExplorerMode.sunburst.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
            size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        func map() -> DiskMapNSView? { AppLibraryFixture.views(host).compactMap { $0 as? DiskMapNSView }.first }
        let mounted = try XCTUnwrap(map())
        let bounds = mounted.convert(mounted.bounds, to: host)
        let location = root + "/Projects"
        let index = try XCTUnwrap(mounted.regions.firstIndex { $0.part.path == location })
        let space = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49))
        mounted.highlight(index, animated: false)
        XCTAssertTrue(mounted.handleKey(space))
        XCTAssertEqual(store.selectedPaths, [location])

        let original = try XCTUnwrap(store.status)
        let replacement = Status(version: original.version, scan: .init(running: false),
            last: Meta(id: "replacement", time: "2026-11-15T12:01:00Z", root: root, scanned: 100, files: 1),
            defaultRoot: root, fullDiskAccess: true, access: original.access, askAvailable: false, sandboxed: true)
        store.accept(replacement)
        host.layoutSubtreeIfNeeded()
        XCTAssertFalse(mounted.isInteractive)
        XCTAssertTrue(store.selectedPaths.isEmpty)
        mounted.highlight(index, animated: false)
        XCTAssertFalse(mounted.handleKey(space))

        await DesktopTransport.shared.failTree(true)
        await store.load(force: true)
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(store.browsePath, root)
        XCTAssertEqual(store.exploreState.folderFailure?.path, root)
        XCTAssertTrue(map() === mounted)
        XCTAssertFalse(mounted.isInteractive)
        XCTAssertEqual(mounted.convert(mounted.bounds, to: host), bounds)

        await DesktopTransport.shared.failTree(false)
        await DesktopTransport.shared.holdOverviewRead("tree")
        let pending = Task { await store.load(force: true) }
        await DesktopTransport.shared.waitUntilHeld()
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(map() === mounted)
        XCTAssertFalse(mounted.isInteractive)
        XCTAssertEqual(mounted.configuration?.root, previous.root)
        let updating = try? RenderedViewText.frames(in: host, labels: ["Updating map"],
            region: CGRect(x: 100, y: 58, width: 1080, height: 44))
        await DesktopTransport.shared.release()
        await pending.value
        host.layoutSubtreeIfNeeded()
        XCTAssertNotNil(updating?["Updating map"])

        XCTAssertTrue(map() === mounted)
        XCTAssertTrue(mounted.isInteractive)
        XCTAssertEqual(mounted.convert(mounted.bounds, to: host), bounds)
        XCTAssertNotEqual(mounted.configuration?.root, previous.root)
        XCTAssertTrue(store.selectedPaths.isEmpty)
        await store.stop()
    }

    func testEveryModeKeepsThePanelAndOuterFooterOnTheSameEdges() async throws {
        await DesktopTransport.shared.reset()
        for (size, scheme) in [(CGSize(width: 1200, height: 740), ColorScheme.light),
                               (CGSize(width: 1380, height: 900), ColorScheme.dark)] {
            let suite = "ebb.browse-file-modes." + UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            defaults.set(ExplorerMode.sunburst.rawValue, forKey: "explore.mode")
            let store = try fixture(path: "/scan")
            store.section = .explore
            await store.load()
            let view = EbbWorkspaceView(store: store).defaultAppStorage(defaults).environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(view, size: size, appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let savedEdges = try panelEdges(in: host)
            let map = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DiskMapNSView }.first)
            let mapBounds = map.convert(map.bounds, to: host)
            let contents = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.last)
            let contentsBounds = contents.convert(contents.bounds, to: host)
            for mode in [ExplorerMode.treemap, .icicle, .sunburst] {
                let retiredGeneration = map.generation
                defaults.set(mode.rawValue, forKey: "explore.mode")
                await waitForLayout(in: host) {
                    AppLibraryFixture.views(host).compactMap { $0 as? DiskMapNSView }.first?.configuration?.mode == mode
                }
                let current = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DiskMapNSView }.first)
                XCTAssertEqual(current.configuration?.mode, mode)
                XCTAssertTrue(current === map, "Changing chart modes should keep the native view.")
                XCTAssertNotEqual(current.generation, retiredGeneration, "An action from the old chart must be retired.")
                XCTAssertEqual(current.convert(current.bounds, to: host), mapBounds)
                XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === contents })
                XCTAssertEqual(contents.convert(contents.bounds, to: host), contentsBounds)
                XCTAssertEqual(try panelEdges(in: host), savedEdges)
            }
            defaults.set(ExplorerMode.list.rawValue, forKey: "explore.mode")
            await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == 1 }
            let list = try XCTUnwrap(table(in: host))
            XCTAssertEqual(list.numberOfRows, 1)
            XCTAssertEqual(try panelEdges(in: host), savedEdges)
            try render(host, stage: "list-\(Int(size.width))")
            defaults.set(ExplorerMode.files.rawValue, forKey: "explore.mode")
            await waitForLayout(in: host) {
                self.table(in: host)?.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("files"))?.isHidden == true
                    && self.table(in: host)?.isEnabled == true
            }
            let table = try XCTUnwrap(table(in: host))
            XCTAssertTrue(table === list, "Changing file modes preserves the native table.")
            XCTAssertEqual(table.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("files"))?.isHidden, true, "The file mode must be displayed before measuring.")
            try render(host, stage: "large-files-\(Int(size.width))")
            XCTAssertEqual(try panelEdges(in: host), savedEdges, "Map and file modes share the exterior panel and lower rule.")
            await DesktopTransport.shared.release()
            await store.stop()
        }
    }

    func testFirstFileReadReportsProgressBelowTheTable() async throws {
        for (mode, endpoint, label) in [(ExplorerMode.list, "directory", "Reading folder"), (.files, "files", "Reading large files")] {
            await DesktopTransport.shared.reset()
            await DesktopTransport.shared.holdOverviewRead(endpoint)
            let store = try fixture()
            let suite = "ebb.file-status." + UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defaults.set(mode.rawValue, forKey: "explore.mode")
            defer { defaults.removePersistentDomain(forName: suite) }
            store.section = .explore
            let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
                size: CGSize(width: 1200, height: 740))
            defer { window.contentView = nil }
            await DesktopTransport.shared.waitUntilHeld()
            host.layoutSubtreeIfNeeded()
            let pending = Result { try RenderedViewText.frames(in: host, labels: [label]) }
            let bounds = table(in: host)?.enclosingScrollView.map { $0.convert($0.bounds, to: host) }
            await DesktopTransport.shared.release()
            await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == 1 }
            XCTAssertGreaterThan(try XCTUnwrap(pending.get()[label]).minY, host.bounds.height * 0.85)
            XCTAssertNil(try RenderedViewText.frames(in: host, labels: [label, "Review selected"])[label])
            XCTAssertEqual(table(in: host)?.enclosingScrollView.map { $0.convert($0.bounds, to: host) }, bounds)
            await store.stop()
        }
    }

    func testTheFirstListIsUsableWhileTheChartReadIsHeld() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdOverviewRead("tree")
        let root = "/scan/fast"
        let store = try fixture(path: root)
        let suite = "ebb.browse-first-list." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(ExplorerMode.list.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults), size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        store.section = .explore
        let read = Task { await store.load() }
        await DesktopTransport.shared.waitUntilHeld()
        await waitForLayout(in: host) {
            store.exploreState.directory.response?.path == root && self.table(in: host)?.numberOfRows == 1
        }
        XCTAssertTrue(store.loading)
        XCTAssertEqual(store.exploreState.directory.response?.items.first?.path, root + "/small")
        let table = table(in: host)
        XCTAssertEqual(table?.numberOfRows, 1)
        XCTAssertEqual(table?.isEnabled, true, "The independently read List should accept input during the chart read.")
        XCTAssertNil(store.slice)
        table?.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        let space = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                     windowNumber: window.windowNumber, context: nil, characters: " ",
                                     charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49)
        XCTAssertEqual(space.flatMap { table?.keyHandler?($0) }, true)
        XCTAssertEqual(store.selectedPaths, [root + "/small"])
        let saveResult = Result { try render(host, stage: "first-list-chart-still-pending") }
        await DesktopTransport.shared.release()
        await read.value
        try saveResult.get()
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === table })
        XCTAssertEqual(store.slice?.path, root)
        await store.stop()
    }

    func testOlderEngineListPublishesBeforeItsFirstChart() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdOverviewRead("tree")
        let root = "/scan"
        let store = try fixture(path: root)
        store.engineCapabilities = []
        let suite = "ebb.browse-older-list." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(ExplorerMode.list.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults), size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        store.section = .explore
        let read = Task { await store.load() }
        await DesktopTransport.shared.waitUntilHeld()
        await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == 1 }
        let table = table(in: host)
        XCTAssertTrue(store.loading)
        XCTAssertNil(store.slice)
        XCTAssertEqual(table?.numberOfRows, 1)
        XCTAssertEqual(table?.isEnabled, true)
        let space = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                    windowNumber: window.windowNumber, context: nil, characters: " ",
                                    charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49)
        if let table, table.numberOfRows == 1, let space {
            table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            _ = table.keyHandler?(space)
        }
        XCTAssertEqual(store.selectedPaths, [root + "/item"])
        store.exploreState.setFileFilter("unmatched", at: root)
        await waitForLayout(in: host) { table?.numberOfRows == 0 }
        XCTAssertEqual(table?.numberOfRows, 0)
        store.exploreState.setFileFilter("", at: root)
        await waitForLayout(in: host) { table?.numberOfRows == 1 }
        XCTAssertEqual(table?.numberOfRows, 1)
        let reads = await DesktopTransport.shared.count("children")
        XCTAssertEqual(reads, 1, "Filtering scanned rows stays local.")
        await DesktopTransport.shared.release()
        await read.value
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === table })
        await store.stop()
    }

    func testLargeFilesIsUsableWhileTheFirstChartReadIsHeld() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdOverviewRead("tree")
        let store = try fixture(path: "/scan")
        let suite = "ebb.browse-first-large-files." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(ExplorerMode.files.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults), size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        store.section = .explore
        let read = Task { await store.load() }
        await DesktopTransport.shared.waitUntilHeld()
        await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == 1 }
        XCTAssertTrue(store.loading)
        XCTAssertNil(store.slice)
        XCTAssertEqual(table(in: host)?.numberOfRows, 1)
        XCTAssertEqual(table(in: host)?.isEnabled, true)
        await DesktopTransport.shared.release()
        await read.value
        await store.stop()
    }

    func testFailedLargeFilesReadCannotEnableAnotherFoldersRows() async throws {
        await DesktopTransport.shared.reset()
        let root = "/scan"
        let next = root + "/Archive"
        let store = try fixture(path: root)
        store.section = .explore
        await store.load()
        let suite = "ebb.browse-large-files-failure." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(ExplorerMode.files.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults), size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == 1 }
        let table = try XCTUnwrap(table(in: host))
        XCTAssertTrue(table.isEnabled)
        let initialEdges = try panelEdges(in: host)

        await DesktopTransport.shared.failFiles(at: next)
        await store.openFolder(next)
        await waitForLayout(in: host) {
            if case .failed = store.exploreState.largeFiles { return true }
            return false
        }
        guard case .failed(let query, _) = store.exploreState.largeFiles else { return XCTFail("The file read did not fail inline.") }
        XCTAssertEqual(query.path, next)
        XCTAssertNil(store.error)
        XCTAssertEqual(store.browsePath, next)
        XCTAssertFalse(table.isEnabled, "A failed Archive request must not enable entries from the previous folder.")
        XCTAssertFalse(table.isHiddenOrHasHiddenAncestor)
        if table.numberOfRows > 0 {
            table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        }
        let space = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49))
        _ = table.keyHandler?(space)
        XCTAssertTrue(store.selectedPaths.isEmpty, "Space must not include a file from the previous folder.")
        XCTAssertEqual(try panelEdges(in: host), initialEdges)
        let copy = try RenderedViewText.frames(in: host, labels: ["open Archive", "Stay here", "Retry"])
        XCTAssertNotNil(copy["open Archive"])
        XCTAssertNotNil(copy["Stay here"])
        XCTAssertNotNil(copy["Retry"])
        try render(host, stage: "large-files-failed")

        await DesktopTransport.shared.failFiles(at: nil)
        await store.exploreState.loadLargeFiles(client: try XCTUnwrap(store.client), query: query)
        await waitForLayout(in: host) { table.isEnabled }
        XCTAssertTrue(table === self.table(in: host))
        XCTAssertTrue(table.isEnabled)
        XCTAssertEqual(store.exploreState.largeFiles.items(for: query)?.first?.path, next + "/item")
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        XCTAssertTrue(table.keyHandler?(space) == true)
        XCTAssertEqual(store.selectedPaths, [next + "/item"])
        XCTAssertEqual(try panelEdges(in: host), initialEdges)
        try render(host, stage: "large-files-recovered")
        await store.stop()
    }

    func testAnEmptyListStaysEmptyWhenTheChartFails() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdOverviewRead("tree")
        await DesktopTransport.shared.failTree(true)
        let root = "/scan/empty"
        await DesktopTransport.shared.emptyDirectory(at: root)
        let store = try fixture(path: root)
        let suite = "ebb.browse-empty-list." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(ExplorerMode.list.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults)
            .transaction { $0.disablesAnimations = true }, size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        store.section = .explore
        let read = Task { await store.load() }
        await DesktopTransport.shared.waitUntilHeld()
        await waitForLayout(in: host) { store.exploreState.directory.response?.path == root }
        let region = CGRect(x: 112, y: 162, width: 1064, height: 440)
        let labels = ["No files or folders to show", "Reading folder", "Couldn’t read this folder", "No scan yet"]
        let before = Result { try RenderedViewText.frames(in: host, labels: labels, region: region) }
        await DesktopTransport.shared.release()
        await read.value
        host.layoutSubtreeIfNeeded()
        let after = try RenderedViewText.frames(in: host, labels: labels, region: region)
        XCTAssertEqual(store.exploreState.folderFailure?.path, root)
        XCTAssertTrue(store.exploreState.directory.response?.items.isEmpty == true)
        for frame in [try before.get(), after] {
            XCTAssertNotNil(frame[labels[0]])
            for label in labels.dropFirst() { XCTAssertNil(frame[label]) }
        }
        await store.stop()
    }

    func testListDisablesThePreviousFolderDuringNavigation() async throws {
        await DesktopTransport.shared.reset()
        let store = try fixture(path: "/scan")
        store.section = .explore
        await store.load()
        let suite = "ebb.browse-stale-list." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(ExplorerMode.list.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults), size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == 1 }
        let previous = try XCTUnwrap(table(in: host))
        XCTAssertTrue(previous.isEnabled)
        await DesktopTransport.shared.holdOverviewRead("directory")
        let next = "/scan/Archive"
        let read = Task { await store.openFolder(next) }
        await DesktopTransport.shared.waitUntilHeld()
        await read.value
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(store.browsePath, next)
        XCTAssertEqual(previous.numberOfRows, 1)
        XCTAssertFalse(previous.isHiddenOrHasHiddenAncestor, "The previous rows stay visible while the new folder is read.")
        XCTAssertFalse(previous.isEnabled)
        await DesktopTransport.shared.release()
        await waitForLayout(in: host) {
            store.exploreState.directory.response?.path == next && previous.isEnabled
        }
        XCTAssertEqual(store.browsePath, next)
        XCTAssertTrue(previous === table(in: host))
        XCTAssertTrue(previous.isEnabled)
        XCTAssertEqual(store.exploreState.directory.response?.items.first?.path, next + "/small")
        await store.stop()
    }

    func testListKeepsItsRowsWhileFilteringAndHidesThemAfterAnError() async throws {
        await DesktopTransport.shared.reset()
        let root = "/scan"
        let store = try fixture(path: root)
        store.section = .explore
        await store.load()
        let suite = "ebb.browse-list-filter." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(ExplorerMode.list.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
            size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == 1 }
        let table = try XCTUnwrap(table(in: host))
        XCTAssertEqual(table.numberOfRows, 1, "Expected the initial listing before holding the filter read.")
        let client = try XCTUnwrap(store.client)
        let scan = try XCTUnwrap(store.status?.last)
        let initialBounds = try panelEdges(in: host)

        await DesktopTransport.shared.holdOverviewRead("directory")
        await DesktopTransport.shared.failListing(at: root)
        store.exploreState.setFileFilter("small", at: root)
        await DesktopTransport.shared.waitUntilHeld()
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(table.numberOfRows, 1)
        XCTAssertFalse(table.isHiddenOrHasHiddenAncestor)
        XCTAssertFalse(table.isEnabled)
        XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["Updating file list"])["Updating file list"])
        await DesktopTransport.shared.release()

        let query = DirectoryQuery(path: root, scanID: scan.id, revision: store.exploreState.directoryRevision,
                                   client: ObjectIdentifier(client), source: .live(filter: "small", limit: 2000))
        await waitForLayout(in: host) { table.isHiddenOrHasHiddenAncestor }
        XCTAssertNotNil(store.exploreState.directory.error(for: query))
        XCTAssertTrue(table.isHiddenOrHasHiddenAncestor)
        XCTAssertFalse(table.isEnabled)
        XCTAssertNil(store.error)
        XCTAssertEqual(try panelEdges(in: host), initialBounds)

        await DesktopTransport.shared.failListing(at: nil)
        await store.exploreState.loadDirectory(client: client, query: query)
        await waitForLayout(in: host) { table.isEnabled }
        XCTAssertTrue(table === self.table(in: host))
        XCTAssertTrue(table.isEnabled)
        XCTAssertEqual(try panelEdges(in: host), initialBounds)
        await store.stop()
    }

    func testListSearchFollowsTheVerifiedFolderAndRestoresEachFoldersQuery() async throws {
        await DesktopTransport.shared.reset()
        let root = "/scan", child = root + "/Archive"
        func item(_ folder: String, _ name: String) -> FileItem {
            FileItem(path: folder + "/" + name, name: name, kind: "file", alloc: 4096, bytes: 4096, files: 1, modified: 1)
        }
        let proof = item(root, "North Proof.pdf"), archive = item(child, "Archive Reference.mov")
        await DesktopTransport.shared.listDirectory(root, items: [proof, item(root, "Production Notes.pdf")])
        await DesktopTransport.shared.listDirectory(child, items: [archive, item(child, "Master Export.mov")])
        let store = try fixture(path: root)
        store.section = .explore
        let suite = "ebb.browse-folder-file-search." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(ExplorerMode.list.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
            size: CGSize(width: 1200, height: 740), appearance: NSAppearance(named: .aqua))
        defer { window.contentView = nil }
        addTeardownBlock { await store.stop() }

        func searchField() throws -> NSSearchField {
            try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first {
                $0.placeholderAttributedString?.string == "Filter this folder"
            })
        }
        func type(_ text: String, in field: NSSearchField) throws {
            field.stringValue = text
            XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(field.action), to: field.target, from: field))
        }
        await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == 2 }
        let table = try XCTUnwrap(table(in: host))
        let scroll = try XCTUnwrap(table.enclosingScrollView)
        let originalFrame = scroll.convert(scroll.bounds, to: host)
        let originField = try searchField()
        let fieldFrame = originField.convert(originField.bounds, to: host)
        let retiredAction = try XCTUnwrap(originField.action)
        let retiredTarget = try XCTUnwrap(originField.target)
        try type("proof", in: originField)
        await waitForLayout(in: host) { store.exploreState.directory.response?.items == [proof] && table.isEnabled }
        XCTAssertEqual(store.exploreState.directory.response?.items, [proof])
        store.selectedPaths = [proof.path]

        await DesktopTransport.shared.holdOverviewRead("directory")
        let navigation = Task { await store.openFolder(child) }
        await DesktopTransport.shared.waitUntilHeld()
        await navigation.value
        host.layoutSubtreeIfNeeded()
        let pending = Result {
            XCTAssertTrue(try searchField() === originField)
            XCTAssertFalse(originField.isEnabled, "Input stays with the visible folder while another folder loads.")
            XCTAssertEqual(originField.stringValue, "proof")
            XCTAssertFalse(table.isEnabled)
            XCTAssertEqual(table.numberOfRows, 1)
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), originalFrame)
            try render(host, stage: "file-search-held")
        }
        await DesktopTransport.shared.release()
        try pending.get()
        await waitForLayout(in: host) { store.exploreState.directory.response?.path == child && table.isEnabled }
        let childField = try searchField()
        XCTAssertNotIdentical(childField, originField)
        XCTAssertTrue(childField.isEnabled)
        XCTAssertEqual(childField.stringValue, "")
        XCTAssertEqual(table.numberOfRows, 2)
        XCTAssertEqual(childField.convert(childField.bounds, to: host), fieldFrame)
        XCTAssertTrue(self.table(in: host) === table)
        XCTAssertEqual(scroll.convert(scroll.bounds, to: host), originalFrame)
        try render(host, stage: "file-search-arrived")

        originField.stringValue = "stale editor"
        _ = NSApp.sendAction(retiredAction, to: retiredTarget, from: originField)
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(childField.stringValue, "")
        try type("reference", in: childField)
        await waitForLayout(in: host) { store.exploreState.directory.response?.items == [archive] && table.isEnabled }
        XCTAssertEqual(store.exploreState.directory.response?.items, [archive])

        await store.openFolder(root)
        await waitForLayout(in: host) { store.exploreState.directory.response?.path == root && table.isEnabled }
        XCTAssertEqual(try searchField().stringValue, "proof")
        XCTAssertEqual(store.exploreState.directory.response?.items, [proof])
        await store.openFolder(child)
        await waitForLayout(in: host) { store.exploreState.directory.response?.path == child && table.isEnabled }
        XCTAssertEqual(try searchField().stringValue, "reference")
        XCTAssertEqual(store.exploreState.directory.response?.items, [archive])
        XCTAssertEqual(store.selectedPaths, [proof.path])
    }

    func testSearchHandoffReadsTheSameFolderWithTheSameFilterAndKeepsItsMapAndSelection() async throws {
        await DesktopTransport.shared.reset()
        let root = "/scan"
        let store = try fixture(path: root)
        store.section = .explore
        await store.load()
        let map = try XCTUnwrap(store.slice)
        store.pages.folders.removeAll()
        let suite = "ebb.browse-handoff." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(ExplorerMode.sunburst.rawValue, forKey: "explore.mode")
        store.exploreState.setContentsFilter("small", at: root)
        store.selectedPaths = [root + "/Keep.dat"]
        XCTAssertEqual(map.root.map { ExploreFolderEntry.listing(root: $0, base: root, query: "small", unique: false, order: .largest).count }, 0)

        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
            size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        let edges = try panelEdges(in: host)
        let treeReads = await DesktopTransport.shared.count("tree")
        let prior = DirectoryQuery(path: root, scanID: try XCTUnwrap(store.status?.last?.id),
            revision: store.exploreState.directoryRevision, client: ObjectIdentifier(try XCTUnwrap(store.client)),
            source: .live(filter: "draft", limit: 2000))
        await store.exploreState.loadDirectory(client: try XCTUnwrap(store.client), query: prior)
        await store.showFolderContents(root, matching: "small", defaults: defaults)
        XCTAssertNotEqual(store.exploreState.requestedDirectory, prior)
        await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == 1 }
        let client = try XCTUnwrap(store.client), scan = try XCTUnwrap(store.status?.last)
        let query = DirectoryQuery(path: root, scanID: scan.id, revision: store.exploreState.directoryRevision,
                                   client: ObjectIdentifier(client), source: .live(filter: "small", limit: 2000))
        XCTAssertEqual(store.exploreState.directory.response(for: query)?.items.map(\.path), [root + "/small"])
        XCTAssertEqual(store.exploreState.fileFilter(at: root), "small")
        XCTAssertEqual(store.exploreState.contentsFilter(at: root), "small")
        XCTAssertEqual(store.selectedPaths, [root + "/Keep.dat"])
        XCTAssertEqual(store.slice, map)
        XCTAssertEqual(try panelEdges(in: host), edges)
        let finalTreeReads = await DesktopTransport.shared.count("tree")
        XCTAssertEqual(treeReads, finalTreeReads)
        await store.stop()
    }

    func testBrowseKeepsTheReviewActionBesideTheResultsAndShowsItsScope() async throws {
        let labels = ["Review selected", "Tick files to remove them", "2 items", "1 suggestion",
                      "Folder details", "Review 3 selected", "1 outside this list"]
        for dark in [false, true] {
            for width in [1112.0, 1292.0] {
                await DesktopTransport.shared.reset()
                let root = "/scan"
                let store = try fixture(path: root)
                store.section = .explore
                await store.load()
                let suite = "ebb.browse-review." + UUID().uuidString
                let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
                defer { defaults.removePersistentDomain(forName: suite) }
                defaults.set(ExplorerMode.list.rawValue, forKey: "explore.mode")
                let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store)
                    .defaultAppStorage(defaults).environment(\.colorScheme, dark ? .dark : .light),
                    size: CGSize(width: width, height: 704), appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
                defer { window.contentView = nil }
                await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == 1 }
                let table = try XCTUnwrap(table(in: host))
                let cell = try XCTUnwrap(table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? NativeFileCell)
                let initial = try RenderedViewText.frames(in: host, labels: labels)
                let actionBefore = try XCTUnwrap(initial["Review selected"])
                XCTAssertNotNil(initial["Tick files to remove them"])
                XCTAssertNil(initial["1 outside this list"])
                let bounds = table.convert(table.bounds, to: host)
                let stage = "review-\(dark ? "dark" : "light")-\(Int(width))"
                try render(host, stage: stage + "-empty")

                cell.check.performClick(nil)
                XCTAssertEqual(store.selectedPaths, [cell.check.filePath])
                store.selectedPaths.insert(root + "/Earlier folder/Client delivery.zip")
                store.selectedFindings.insert("cache")
                host.layoutSubtreeIfNeeded()
                let checked = try RenderedViewText.frames(in: host, labels: labels)
                let action = try XCTUnwrap(checked["Review selected"])
                XCTAssertNil(checked["Review 3 selected"], "Browse should have one review action")
                XCTAssertNotNil(checked["2 items"])
                XCTAssertNotNil(checked["1 suggestion"])
                let hidden = try XCTUnwrap(checked["1 outside this list"])
                XCTAssertTrue(host.bounds.contains(hidden))
                XCTAssertLessThan(hidden.maxX, action.minX)
                XCTAssertEqual(actionBefore.midX, action.midX, accuracy: 3)
                XCTAssertEqual(actionBefore.midY, action.midY, accuracy: 3)
                XCTAssertTrue(host.bounds.contains(action))
                XCTAssertTrue(table === self.table(in: host))
                XCTAssertEqual(table.convert(table.bounds, to: host), bounds)
                try render(host, stage: stage + "-list")

                defaults.set(ExplorerMode.sunburst.rawValue, forKey: "explore.mode")
                await waitForLayout(in: host) { self.table(in: host) == nil }
                let chart = try RenderedViewText.frames(in: host, labels: labels)
                let chartAction = try XCTUnwrap(chart["Review selected"])
                let details = try XCTUnwrap(chart["Folder details"])
                XCTAssertNotNil(chart["2 items"])
                XCTAssertNotNil(chart["1 suggestion"])
                XCTAssertNil(chart["1 outside this list"])
                XCTAssertLessThan(details.maxX, chartAction.minX)
                XCTAssertEqual(chartAction.midX, action.midX, accuracy: 3)
                XCTAssertEqual(chartAction.midY, action.midY, accuracy: 3)
                XCTAssertEqual(store.selectedPaths, [cell.check.filePath, root + "/Earlier folder/Client delivery.zip"])
                XCTAssertEqual(store.selectedFindings, ["cache"])
                try render(host, stage: stage + "-rings")
                await store.stop()
            }
        }
    }

    func testConfirmedDisconnectKeepsTheMapAndReplacesTheReviewActionInPlace() async throws {
        await DesktopTransport.shared.reset()
        let root = "/SampleDisk"
        let store = try fixture(path: root)
        store.section = .explore
        await store.load()
        let suite = "ebb.browse-saved-map." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(ExplorerMode.sunburst.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
            size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        func map() -> DiskMapNSView? { AppLibraryFixture.views(host).compactMap { $0 as? DiskMapNSView }.first }
        await waitForLayout(in: host) { map()?.readyForInteraction == true }
        let mounted = try XCTUnwrap(map())
        let bounds = mounted.convert(mounted.bounds, to: host)
        let builds = mounted.geometryBuilds
        let labels = ["Review selected", "Choose location", "Saved scan"]
        let selected = root + "/previous.mov"
        store.selectedPaths = [selected]
        host.layoutSubtreeIfNeeded()
        let initial = try RenderedViewText.frames(in: host, labels: labels)
        let review = try XCTUnwrap(initial["Review selected"])

        store.liveScan.savedLocationIssue = .unmounted(root)
        await waitForLayout(in: host) {
            (try? RenderedViewText.frames(in: host, labels: ["Choose location"]))?["Choose location"] != nil
        }
        let saved = try RenderedViewText.frames(in: host, labels: labels)
        let choose = try XCTUnwrap(saved["Choose location"])
        XCTAssertNotNil(saved["Saved scan"])
        XCTAssertNil(saved["Review selected"])
        XCTAssertEqual(review.midX, choose.midX, accuracy: 3)
        XCTAssertEqual(review.midY, choose.midY, accuracy: 2)
        XCTAssertTrue(map() === mounted)
        XCTAssertEqual(mounted.convert(mounted.bounds, to: host), bounds)
        XCTAssertEqual(mounted.geometryBuilds, builds)
        XCTAssertFalse(mounted.allowsLiveFileActions())
        XCTAssertEqual(store.selectedPaths, [selected])
        await store.stop()
    }

    func testUnavailableLiveListCanUseRecordedRowsAndReturnWithoutMovingBrowse() async throws {
        await DesktopTransport.shared.reset()
        let root = "/scan"
        let store = try fixture(path: root)
        store.section = .explore
        await store.load()
        let suite = "ebb.browse-list-source." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(ExplorerMode.list.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
            size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == 1 }
        let table = try XCTUnwrap(table(in: host))
        let previous = try XCTUnwrap(store.status?.last)
        let edges = try panelEdges(in: host)
        let client = try XCTUnwrap(store.client)
        await DesktopTransport.shared.failListing(at: root, code: "scan-location-changed")
        store.exploreState.setFileFilter("small", at: root)
        let query = DirectoryQuery(path: root, scanID: previous.id, revision: store.exploreState.directoryRevision,
                                   client: ObjectIdentifier(client), source: .live(filter: "small", limit: 2000))
        await waitForLayout(in: host) { store.exploreState.directory.sourceChanged(for: query) }
        XCTAssertTrue(table.isHiddenOrHasHiddenAncestor)
        XCTAssertFalse(table.isEnabled)
        let labels = ["Live list unavailable", "View saved list", "View saved map", "Choose location"]
        let frames = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label))) }
        XCTAssertEqual(try panelEdges(in: host), edges)
        XCTAssertEqual(store.status?.last, previous)
        XCTAssertEqual(store.browsePath, root)
        XCTAssertNil(store.error)

        let selected = root + "/small"
        store.selectedPaths = [selected]
        let recorded = FileItem(path: root + "/item", name: "Recorded item", kind: "file", alloc: 100, bytes: 100, files: 1, modified: 1)
        await DesktopTransport.shared.failListing(at: nil)
        await DesktopTransport.shared.listDirectory(root, items: [recorded])
        await DesktopTransport.shared.holdOverviewRead("children")
        store.exploreState.recordedDirectory = .init(scanID: previous.id, client: ObjectIdentifier(client))
        await DesktopTransport.shared.waitUntilHeld()
        host.layoutSubtreeIfNeeded()
        XCTAssertFalse(table.isEnabled)
        XCTAssertTrue(table.isHiddenOrHasHiddenAncestor)
        await DesktopTransport.shared.release()
        let saved = DirectoryQuery(path: root, scanID: previous.id, revision: store.exploreState.directoryRevision,
                                   client: ObjectIdentifier(client), source: .scanned)
        await waitForLayout(in: host) { store.exploreState.directory.response(for: saved) != nil && table.isEnabled }
        XCTAssertEqual(table.numberOfRows, 0, "The live filter must also apply to the saved rows.")
        store.exploreState.setFileFilter("", at: root)
        await waitForLayout(in: host) { table.numberOfRows == 1 }
        XCTAssertFalse(table.isHiddenOrHasHiddenAncestor)
        XCTAssertTrue(table.isEnabled)
        XCTAssertEqual(try panelEdges(in: host), edges)
        XCTAssertEqual(store.selectedPaths, [selected])
        let recordedLabels = ["Saved list", "Try live list", recorded.name]
        let recordedFrames = try RenderedViewText.frames(in: host, labels: recordedLabels)
        for label in recordedLabels { XCTAssertNotNil(recordedFrames[label], label) }

        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        func sendKey(_ text: String, code: UInt16) -> Bool? {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text,
                isARepeat: false, keyCode: code).flatMap { table.keyHandler?($0) }
        }
        XCTAssertEqual(sendKey(" ", code: 49), true)
        XCTAssertEqual(store.selectedPaths, [selected])
        let menu = try XCTUnwrap(table.contextMenuProvider?(0))
        XCTAssertFalse(menu.items.contains { $0.title == "Show in Finder" || $0.title == "Add to cleanup" })
        XCTAssertEqual(sendKey("\r", code: 36), true)
        let detail = try XCTUnwrap(store.exploreState.detailTarget)
        XCTAssertEqual(detail.recordedItem?.path, root + "/item")
        let reads = await DesktopTransport.shared.count("explain")
        XCTAssertEqual(reads, 0)

        store.exploreState.detailTarget = nil
        await DesktopTransport.shared.listDirectory(root, items: [FileItem(path: selected, name: "small", kind: "file",
            alloc: 4096, bytes: 4096, files: 1, modified: 1)])
        await DesktopTransport.shared.holdOverviewRead("directory")
        store.exploreState.recordedDirectory = nil
        await DesktopTransport.shared.waitUntilHeld()
        host.layoutSubtreeIfNeeded()
        XCTAssertFalse(table.isEnabled)
        XCTAssertTrue(table.isHiddenOrHasHiddenAncestor)
        await DesktopTransport.shared.release()
        let restored = DirectoryQuery(path: root, scanID: previous.id, revision: store.exploreState.directoryRevision,
                                      client: ObjectIdentifier(client), source: .live(filter: "", limit: 2000))
        await waitForLayout(in: host) { store.exploreState.directory.response(for: restored) != nil && table.isEnabled }
        XCTAssertEqual(table.numberOfRows, 1)
        XCTAssertEqual(try panelEdges(in: host), edges)
        XCTAssertEqual(store.selectedPaths, [selected])
        await store.stop()
    }

    func testFileModesOpenTheNextFolderBeforeItsMapAndSurviveAMapFailure() async throws {
        for (mode, live, filename) in [(ExplorerMode.list, true, "small"), (.list, false, "item"), (.files, true, "item")] {
            await DesktopTransport.shared.reset()
            let store = try fixture(path: "/scan")
            if !live { store.engineCapabilities = [] }
            store.section = .explore
            await store.load()
            let suite = "ebb.browse-next-folder." + UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defaults.set(mode.rawValue, forKey: "explore.mode")
            defer { defaults.removePersistentDomain(forName: suite) }
            let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
                size: CGSize(width: 1200, height: 740))
            defer { window.contentView = nil }
            await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == 1 }
            let table = try XCTUnwrap(table(in: host))
            XCTAssertEqual(table.numberOfRows, 1)
            let initial = try panelEdges(in: host)
            await DesktopTransport.shared.holdOverviewRead("tree")
            let next = "/scan/Archive + notes"
            let navigation = Task { await store.openFolder(next) }
            await DesktopTransport.shared.waitUntilHeld()
            await waitForLayout(in: host) { store.browsePath == next && table.isEnabled }
            XCTAssertTrue(store.loading)
            XCTAssertEqual(store.browsePath, next, mode.rawValue)
            XCTAssertTrue(table.isEnabled)
            let space = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: " ", charactersIgnoringModifiers: " ",
                isARepeat: false, keyCode: 49)
            table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            XCTAssertEqual(space.flatMap { table.keyHandler?($0) }, true)
            XCTAssertEqual(store.selectedPaths, [next + "/" + filename])
            let whileWaiting = Result { try panelEdges(in: host) }

            await DesktopTransport.shared.failTree(true)
            await DesktopTransport.shared.release()
            await navigation.value
            await waitForLayout(in: host) { !store.loading }
            XCTAssertEqual(store.exploreState.folderFailure?.path, next)
            XCTAssertEqual(store.browsePath, next)
            XCTAssertTrue(table.isEnabled)
            XCTAssertTrue(table === self.table(in: host))
            XCTAssertNil(store.error)
            XCTAssertEqual(try whileWaiting.get(), initial)
            XCTAssertEqual(try panelEdges(in: host), initial)
            let endpoint = mode == .files ? "files" : live ? "directory" : "children"
            let beforeRetry = await DesktopTransport.shared.count(endpoint)
            XCTAssertEqual(beforeRetry, 2)

            await DesktopTransport.shared.failTree(false)
            await store.openFolder(next)
            XCTAssertEqual(store.slice?.path, next)
            XCTAssertNil(store.exploreState.folderFailure)
            XCTAssertEqual(store.selectedPaths, [next + "/" + filename])
            let afterRetry = await DesktopTransport.shared.count(endpoint)
            XCTAssertEqual(afterRetry, beforeRetry, "Retrying the map must reuse the current file result.")
            await store.stop()
        }
    }

    func testFileModesKeepTheDisplayedFolderWhileItsReplacementRowsAreHeld() async throws {
        for (mode, endpoint, filename) in [(ExplorerMode.list, "directory", "small"), (.list, "children", "item"), (.files, "files", "item")] {
            await DesktopTransport.shared.reset()
            let root = "/scan"
            let destination = root + "/Archive Studio"
            let store = try fixture(path: root)
            if endpoint == "children" { store.engineCapabilities = [] }
            store.section = .explore
            await store.load()
            let suite = "ebb.browse-held-rows." + UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defaults.set(ExplorerMode.sunburst.rawValue, forKey: "explore.mode")
            defer { defaults.removePersistentDomain(forName: suite) }
            let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
                size: CGSize(width: 1200, height: 740), appearance: NSAppearance(named: .aqua))
            defer { window.contentView = nil }
            XCTAssertNil(table(in: host))
            defaults.set(mode.rawValue, forKey: "explore.mode")
            await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == 1 }
            let table = try XCTUnwrap(table(in: host))
            let edges = try panelEdges(in: host)
            let existingDraft = root + "/" + filename
            store.selectedPaths = [existingDraft]
            let space = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: " ", charactersIgnoringModifiers: " ",
                isARepeat: false, keyCode: 49))
            table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)

            await DesktopTransport.shared.holdOverviewRead(endpoint)
            await store.openFolder(destination)
            await DesktopTransport.shared.waitUntilHeld()
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(store.slice?.path, destination)
            XCTAssertNil(store.pendingFolderPath, "The faster chart read has finished.")
            XCTAssertTrue(table === self.table(in: host))
            XCTAssertFalse(table.isHiddenOrHasHiddenAncestor, endpoint)
            XCTAssertFalse(table.isEnabled, endpoint)
            XCTAssertEqual(table.numberOfRows, 1, endpoint)
            XCTAssertEqual(table.keyHandler?(space), false, endpoint)
            XCTAssertEqual(store.selectedPaths, [existingDraft])
            XCTAssertEqual(try panelEdges(in: host), edges)
            let heading = CGRect(x: 100, y: 52, width: 1080, height: 108)
            let pending = try RenderedViewText.frames(in: host, labels: ["Opening Archive Studio"], region: heading)
            XCTAssertNotNil(pending["Opening Archive Studio"], endpoint)

            await DesktopTransport.shared.release()
            await waitForLayout(in: host) { table.isEnabled }
            XCTAssertTrue(table.isEnabled, endpoint)
            XCTAssertFalse(table.isHiddenOrHasHiddenAncestor)
            XCTAssertTrue(table === self.table(in: host))
            XCTAssertEqual(try panelEdges(in: host), edges)
            table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            XCTAssertEqual(table.keyHandler?(space), true)
            XCTAssertEqual(store.selectedPaths, [existingDraft, destination + "/" + filename])
            await store.stop()
        }
    }

    func testStayingInFileModesRestoresTheVerifiedRowsWithoutAnotherRead() async throws {
        for (mode, endpoint, filename) in [(ExplorerMode.list, "directory", "small"), (.list, "children", "item"), (.files, "files", "item")] {
            await DesktopTransport.shared.reset()
            let root = "/scan", destination = "/scan/Archive Studio"
            let store = try fixture(path: root)
            if endpoint == "children" { store.engineCapabilities = [] }
            store.section = .explore
            await store.load()
            let suite = "ebb.browse-stay-in-table." + UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defaults.set(mode.rawValue, forKey: "explore.mode")
            defer { defaults.removePersistentDomain(forName: suite) }
            let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
                size: CGSize(width: 1200, height: 740))
            defer { window.contentView = nil }
            await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == 1 }
            let table = try XCTUnwrap(table(in: host))
            let initial = try panelEdges(in: host)
            let oldMap = try XCTUnwrap(store.slice)
            let footer = CGRect(x: 88, y: host.isFlipped ? host.bounds.height - 36 : 0, width: 450, height: 36)
            let initialFooter = try RenderedViewPixels.bytes(in: host, region: footer)
            let footerWords = try RenderedViewText.frames(in: host, labels: ["Scan location"], region: footer)
            XCTAssertNotNil(footerWords["Scan location"])
            let draft = root + "/" + filename
            store.selectedPaths = [draft]
            let oldDirectory = store.exploreState.directory.latest?.query
            let oldFiles = store.exploreState.cachedLargeFiles?.query

            await DesktopTransport.shared.holdOverviewRead(endpoint)
            await store.openFolder(destination)
            await DesktopTransport.shared.waitUntilHeld()
            host.layoutSubtreeIfNeeded()
            let request = store.pages.request
            let feedback = Result {
                try render(host, stage: "stay-in-file-mode-" + endpoint)
                return try RenderedViewText.frames(in: host, labels: ["Stay here", "Opening Archive Studio"],
                    region: CGRect(x: 100, y: 52, width: 1080, height: 108))
            }
            XCTAssertEqual(store.slice?.path, destination)
            XCTAssertFalse(table.isEnabled)
            XCTAssertTrue(try RenderedViewPixels.bytes(in: host, region: footer) == initialFooter,
                "The status bar must stay anchored to scan-wide totals while a different folder opens.")
            XCTAssertTrue(store.stayInBrowseFileFolder(root, cancelling: destination, request: request))
            if let oldDirectory { store.exploreState.restoreDirectoryAfterCancelling(to: oldDirectory) }
            if let oldFiles { store.exploreState.restoreLargeFilesAfterCancelling(to: oldFiles) }
            await waitForLayout(in: host) { table.isEnabled }
            XCTAssertTrue(table.isEnabled, endpoint)
            XCTAssertEqual(store.slice, oldMap)
            XCTAssertEqual(store.browsePath, root)
            XCTAssertEqual(store.selectedPaths, [draft])
            XCTAssertTrue(try panelEdges(in: host) == initial)

            await DesktopTransport.shared.release()
            host.layoutSubtreeIfNeeded()
            let reads = await DesktopTransport.shared.count(endpoint)
            XCTAssertEqual(reads, 2, "Return uses the verified rows for \(endpoint).")
            XCTAssertTrue(table === self.table(in: host))
            XCTAssertEqual(table.numberOfRows, 1)
            XCTAssertEqual(store.browsePath, root)
            XCTAssertNotNil(try feedback.get()["Stay here"])
            XCTAssertNotNil(try feedback.get()["Opening Archive Studio"])

            await DesktopTransport.shared.holdOverviewRead(endpoint)
            await store.openFolder(destination)
            await DesktopTransport.shared.waitUntilHeld()
            XCTAssertFalse(store.stayInBrowseFileFolder(root, cancelling: destination, request: request),
                "An earlier Stay here action cannot cancel a newer opening for the same destination.")
            await DesktopTransport.shared.release()
            await waitForLayout(in: host) { table.isEnabled && store.browsePath == destination }
            XCTAssertTrue(table.isEnabled)
            XCTAssertEqual(store.browsePath, destination)
            await store.stop()
        }
    }

    func testFailedFileOpenKeepsTheMountedTableAndRestoresItsVerifiedRows() async throws {
        for (mode, endpoint) in [(ExplorerMode.list, "directory"), (.list, "children"), (.files, "files")] {
            await DesktopTransport.shared.reset()
            let root = "/scan", destination = "/scan/Archive Studio"
            let store = try fixture(path: root)
            if endpoint == "children" { store.engineCapabilities = [] }
            store.section = .explore
            await store.load()
            let suite = "ebb.browse-failed-open." + UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defaults.set(mode.rawValue, forKey: "explore.mode")
            defer { defaults.removePersistentDomain(forName: suite) }
            let appearance: NSAppearance.Name = mode == .files ? .darkAqua : .aqua
            let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
                size: CGSize(width: 1050, height: 680), appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == 1 }
            let table = try XCTUnwrap(table(in: host))
            let scroll = try XCTUnwrap(table.enclosingScrollView)
            let initialFrame = scroll.convert(scroll.bounds, to: host)
            let originalDirectory = store.exploreState.directory.latest?.query
            let originalFiles = store.exploreState.cachedLargeFiles?.query
            let draft = root + "/" + (endpoint == "directory" ? "small" : "item")
            store.selectedPaths = [draft]

            if endpoint == "files" {
                await DesktopTransport.shared.failFiles(at: destination)
            } else {
                await DesktopTransport.shared.failListing(at: destination, code: "fixture-list-failure")
            }
            await store.openFolder(destination)
            let destinationDirectory = originalDirectory.map {
                DirectoryQuery(path: destination, scanID: $0.scanID, revision: $0.revision, client: $0.client, source: $0.source)
            }
            let destinationFiles = originalFiles.map {
                LargeFilesQuery(path: destination, scanID: $0.scanID, revision: $0.revision, client: $0.client,
                    minimumBytes: $0.minimumBytes, olderThanDays: $0.olderThanDays)
            }
            await waitForLayout(in: host) {
                (store.exploreState.directory.error(for: destinationDirectory) ??
                    store.exploreState.largeFiles.failure(for: destinationFiles)) != nil && !table.isEnabled
            }
            XCTAssertEqual(store.browseTargetPath, destination, endpoint)
            XCTAssertTrue(table === self.table(in: host), endpoint)
            XCTAssertFalse(table.isHiddenOrHasHiddenAncestor, endpoint)
            XCTAssertFalse(table.isEnabled, endpoint)
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), initialFrame, endpoint)
            try render(host, stage: "failed-file-open-" + endpoint)
            let feedback = try RenderedViewText.frames(in: host,
                labels: ["Archive Studio", "Stay here", "Retry", "Filter this folder"],
                region: CGRect(x: 84, y: 55, width: 960, height: 54))
            XCTAssertNil(feedback["Filter this folder"], endpoint)
            let name = try XCTUnwrap(feedback["Archive Studio"], endpoint)
            let stay = try XCTUnwrap(feedback["Stay here"], endpoint)
            let retry = try XCTUnwrap(feedback["Retry"], endpoint)
            XCTAssertLessThan(name.maxX, stay.minX, endpoint)
            // Vision can extend the recognized boxes into the gap between controls.
            let boundary = ceil((stay.maxX + retry.minX) / 2)
            let actions = stay.union(retry).insetBy(dx: -4, dy: -4)
            let stayInk = try RenderedViewPixels.inkBounds(in: host, region: CGRect(
                x: actions.minX, y: actions.minY, width: boundary - actions.minX, height: actions.height))
            let retryInk = try RenderedViewPixels.inkBounds(in: host, region: CGRect(
                x: boundary, y: actions.minY, width: actions.maxX - boundary, height: actions.height))
            XCTAssertGreaterThanOrEqual(retryInk.minX - stayInk.maxX, 4, endpoint)

            let request = store.pages.request
            XCTAssertTrue(store.stayInBrowseFileFolder(root, cancelling: destination, request: request))
            if let originalDirectory { store.exploreState.restoreDirectoryAfterCancelling(to: originalDirectory) }
            if let originalFiles { store.exploreState.restoreLargeFilesAfterCancelling(to: originalFiles) }
            XCTAssertTrue(originalDirectory.map { store.exploreState.directory.response(for: $0) != nil } ??
                (store.exploreState.largeFiles.items(for: originalFiles) != nil), endpoint)
            await waitForLayout(in: host) { table.isEnabled }
            XCTAssertTrue(table.isEnabled, endpoint)
            XCTAssertEqual(table.numberOfRows, 1, endpoint)
            XCTAssertEqual(store.selectedPaths, [draft], endpoint)
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), initialFrame, endpoint)
            let reads = await DesktopTransport.shared.count(endpoint)
            XCTAssertEqual(reads, 2, endpoint)
            await store.stop()
        }
    }

    func testNavigatingToAnUnreadableMapKeepsThePreviousMapAndShowsInlineRetry() async throws {
        await DesktopTransport.shared.reset()
        let store = try fixture(path: "/scan")
        store.section = .explore
        await store.load()
        let suite = "ebb.browse-map-retry." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(ExplorerMode.sunburst.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
            size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        let initial = try panelEdges(in: host)
        let map = store.slice
        let next = "/scan/Archive"

        await DesktopTransport.shared.failTree(true)
        await store.openFolder(next)
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(store.slice, map)
        XCTAssertEqual(store.browsePath, "/scan")
        XCTAssertEqual(store.exploreState.folderFailure?.path, next)
        XCTAssertNil(store.error)
        XCTAssertEqual(try panelEdges(in: host), initial)
        try render(host, stage: "map-failure")
        let region = CGRect(x: 100, y: 58, width: 1080, height: 44)
        let labels = ["Map unavailable for Archive", "Retry"]
        let failed = try RenderedViewText.frames(in: host, labels: labels, region: region)
        XCTAssertNotNil(failed["Map unavailable for Archive"])
        XCTAssertNotNil(failed["Retry"])

        await DesktopTransport.shared.failTree(false)
        await store.openFolder(next)
        host.layoutSubtreeIfNeeded()
        XCTAssertNil(store.exploreState.folderFailure)
        XCTAssertEqual(store.slice?.path, next)
        XCTAssertEqual(try panelEdges(in: host), initial)
        let recovered = try RenderedViewText.frames(in: host, labels: labels, region: region)
        XCTAssertTrue(recovered.isEmpty)
        await store.stop()
    }

    func testStayingInBrowseKeepsTheVisibleMapAndIgnoresTheCancelledFolderResponse() async throws {
        for expanded in [false, true] {
            await DesktopTransport.shared.reset()
            let root = "/scan"
            let destination = root + "/Archive"
            let store = try fixture(path: root)
            store.section = .explore
            await store.load()
            store.slice = try OverviewFixture.map(at: root)
            let original = try XCTUnwrap(store.slice)
            store.selectedPaths = [root + "/Projects"]
            if expanded { store.expandedChart = .explorer }
            let suite = "ebb.browse-stay-here." + UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defaults.set(ExplorerMode.sunburst.rawValue, forKey: "explore.mode")
            defer { defaults.removePersistentDomain(forName: suite) }
            let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
                size: CGSize(width: 1112, height: 704), appearance: NSAppearance(named: expanded ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let maps = { AppLibraryFixture.views(host).compactMap { $0 as? DiskMapNSView } }
            let map = try XCTUnwrap(maps().first { $0.isInteractive })
            let initial = map.convert(map.bounds, to: host)
            let builds = map.geometryBuilds
            let titleRow = CGRect(x: 88, y: 0, width: 1024, height: 108)
            let labels = ["Opening Archive", "Stay here"]
            let controlsTop: CGFloat = expanded ? 8 : 64
            let trailing = CGRect(x: 942, y: host.isFlipped ? controlsTop : host.bounds.height - controlsTop - 38,
                                  width: 164, height: 38)
            let controls = try RenderedViewPixels.bytes(in: host, region: trailing)
            try render(host, stage: expanded ? "stay-here-expanded-idle" : "stay-here-idle")
            XCTAssertTrue(try RenderedViewText.frames(in: host, labels: labels, region: titleRow).isEmpty)

            await DesktopTransport.shared.holdOverviewRead("tree")
            let opening = Task { await store.openFolder(destination) }
            await DesktopTransport.shared.waitUntilHeld()
            host.layoutSubtreeIfNeeded()
            let ticket = store.cancellableBrowseOpening
            let feedback = Result {
                try render(host, stage: expanded ? "stay-here-expanded" : "stay-here")
                return try RenderedViewText.frames(in: host, labels: labels, region: titleRow)
            }
            let waitingControls = Result { try RenderedViewPixels.bytes(in: host, region: trailing) }
            XCTAssertEqual(store.browsePath, root)
            XCTAssertEqual(map.convert(map.bounds, to: host), initial)
            if let ticket { store.cancelBrowseOpening(ticket) }
            XCTAssertFalse(store.loading)
            XCTAssertNil(store.pendingFolderPath)

            await DesktopTransport.shared.release()
            await opening.value
            host.layoutSubtreeIfNeeded()
            XCTAssertNotNil(ticket)
            for label in labels { XCTAssertNotNil(try feedback.get()[label], label) }
            XCTAssertTrue(try waitingControls.get() == controls, "The trailing controls must keep their painted positions")
            XCTAssertEqual(store.slice, original)
            XCTAssertNil(store.exploreState.folderFailure)
            XCTAssertEqual(store.selectedPaths, [root + "/Projects"])
            XCTAssertTrue(maps().contains { $0 === map })
            XCTAssertEqual(map.convert(map.bounds, to: host), initial)
            XCTAssertEqual(map.geometryBuilds, builds)
            XCTAssertTrue(try RenderedViewText.frames(in: host, labels: labels, region: titleRow).isEmpty)
            let reads = await DesktopTransport.shared.count("tree")
            XCTAssertEqual(reads, 2, "Staying in the current folder requires no extra tree read")

            await DesktopTransport.shared.holdOverviewRead("tree")
            let reopening = Task { await store.openFolder(destination) }
            await DesktopTransport.shared.waitUntilHeld()
            let laterTicket = store.cancellableBrowseOpening
            XCTAssertNotNil(laterTicket)
            XCTAssertNotEqual(ticket, laterTicket)
            if let ticket { store.cancelBrowseOpening(ticket) }
            XCTAssertEqual(store.cancellableBrowseOpening, laterTicket)
            await DesktopTransport.shared.release()
            await reopening.value
            XCTAssertEqual(store.browsePath, destination)
            XCTAssertNil(store.cancellableBrowseOpening)
            await store.stop()
        }
    }

    func testFailedDestinationNamesTheFolderAndOffersAReturnToTheVerifiedRows() async throws {
        for (mode, live, filename) in [(ExplorerMode.list, true, "small"), (.list, false, "item"), (.files, true, "item")] {
            await DesktopTransport.shared.reset()
            let root = "/scan"
            let destination = root + "/Archive"
            let store = try fixture(path: root)
            if !live { store.engineCapabilities = [] }
            store.section = .explore
            await store.load()
            let suite = "ebb.browse-failed-destination." + UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defaults.set(mode.rawValue, forKey: "explore.mode")
            defer { defaults.removePersistentDomain(forName: suite) }
            let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
                size: CGSize(width: 1200, height: 740), appearance: NSAppearance(named: .aqua))
            defer { window.contentView = nil }
            await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == 1 }
            let table = try XCTUnwrap(table(in: host))
            XCTAssertEqual(table.numberOfRows, 1)
            let edges = try panelEdges(in: host)
            await DesktopTransport.shared.failTree(true)
            await DesktopTransport.shared.failListing(at: destination)
            await DesktopTransport.shared.failFiles(at: destination)
            await store.openFolder(destination)
            let client = try XCTUnwrap(store.client)
            let scan = try XCTUnwrap(store.status?.last)
            let query = DirectoryQuery(path: destination, scanID: scan.id, revision: store.exploreState.directoryRevision,
                client: ObjectIdentifier(client), source: live ? .live(filter: "", limit: 2000) : .scanned)
            await waitForLayout(in: host) {
                if mode == .files {
                    if case .failed(let query, _) = store.exploreState.largeFiles { return query.path == destination }
                    return false
                }
                return store.exploreState.directory.error(for: query) != nil
            }
            XCTAssertEqual(store.browsePath, root)
            XCTAssertEqual(store.browseTargetPath, destination)
            XCTAssertFalse(table.isEnabled)
            XCTAssertFalse(table.isHiddenOrHasHiddenAncestor)
            let space = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: " ", charactersIgnoringModifiers: " ",
                isARepeat: false, keyCode: 49)
            XCTAssertEqual(space.flatMap { table.keyHandler?($0) }, false)
            XCTAssertTrue(store.selectedPaths.isEmpty)
            XCTAssertEqual(try panelEdges(in: host), edges)
            let labels = ["open Archive", "Stay here", "Retry"]
            let region = CGRect(x: 88, y: 55, width: 1112, height: 54)
            let failed = try RenderedViewText.frames(in: host, labels: labels, region: region)
            for label in labels { XCTAssertNotNil(failed[label], "\(mode.rawValue) must display \(label)") }

            await store.openFolder(root)
            await waitForLayout(in: host) { table.isEnabled }
            XCTAssertEqual(store.browseTargetPath, root)
            XCTAssertNil(store.exploreState.folderFailure)
            XCTAssertNil(store.error)
            XCTAssertTrue(table.isEnabled)
            XCTAssertTrue(table === self.table(in: host))
            XCTAssertEqual(try panelEdges(in: host), edges)
            if table.numberOfRows == 1 { table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false) }
            XCTAssertEqual(space.flatMap { table.keyHandler?($0) }, true)
            XCTAssertEqual(store.selectedPaths, [root + "/" + filename])
            await store.stop()
        }
    }

    func testListRoundTripHighlightsTheExactChildWithTheSameMountedTable() async throws {
        await DesktopTransport.shared.reset()
        let root = "/scan", child = root + "/Client Work"
        let folder = FileItem(path: child, name: "Client Work", kind: "dir", alloc: 20, bytes: 20, files: 1, modified: 1)
        let siblings = (0..<70).map { index in
            FileItem(path: root + "/sibling-\(index)", name: "sibling-\(index)", kind: "file",
                     alloc: UInt64(index), bytes: UInt64(index), files: 1, modified: 1)
        }
        await DesktopTransport.shared.listDirectory(root, items: siblings + [folder])
        let store = try fixture(path: root)
        let suite = "ebb.browse-parent-return." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(ExplorerMode.list.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
            size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }

        await store.openFolder(child)
        await waitForLayout(in: host) { store.browsePath == child && self.table(in: host)?.numberOfRows == 1 }
        let table = try XCTUnwrap(table(in: host))
        XCTAssertEqual(table.numberOfRows, 1)
        store.selectedPaths = [child + "/small"]
        await store.openFolder(try XCTUnwrap(store.browseParentPath))
        await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == 71 }
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(table === self.table(in: host))
        XCTAssertEqual(table.numberOfRows, 71)
        let row = table.selectedRow
        guard row >= 0 else { return XCTFail("The returned folder was not highlighted.") }
        XCTAssertTrue(table.visibleRect.contains(table.rect(ofRow: row)))
        XCTAssertEqual((table.view(atColumn: 0, row: row, makeIfNecessary: true) as? NativeFileCell)?.check.filePath, child)
        XCTAssertEqual(store.selectedPaths, [child + "/small"])

        let enter = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
        XCTAssertEqual(table.keyHandler?(enter), true)
        await waitForLayout(in: host) { store.browsePath == child && table.numberOfRows == 1 }
        XCTAssertEqual(store.browsePath, child)
        XCTAssertEqual(store.selectedPaths, [child + "/small"])
        await store.stop()
    }

    func testListReturningToAnAncestorRevealsTheContainingBranchAfterTheListArrives() async throws {
        let root = "/scan"
        let name = "Client work — 東京 — \(String(repeating: "Årsrapport", count: 8)) — final"
        let branch = root + "/" + name
        let descendant = branch + "/Deliveries/2026"
        let folder = FileItem(path: branch, name: name, kind: "dir", alloc: 1, bytes: 1, files: 1, modified: 1)
        let siblings = (0..<100).map { index in
            FileItem(path: root + "/Delivery-\(index).bin", name: "Delivery-\(index).bin", kind: "file",
                     alloc: UInt64(index + 2), bytes: UInt64(index + 2), files: 1, modified: 1)
        }
        for (live, width) in [(true, 1200.0), (false, 1380.0)] {
            await DesktopTransport.shared.reset()
            await DesktopTransport.shared.listDirectory(root, items: siblings + [folder])
            let store = try fixture(path: root)
            if !live { store.engineCapabilities = [] }
            let suite = "ebb.browse-ancestor-return." + UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defaults.set(ExplorerMode.list.rawValue, forKey: "explore.mode")
            defer { defaults.removePersistentDomain(forName: suite) }
            let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
                size: CGSize(width: width, height: 740))
            window.appearance = NSAppearance(named: live ? .darkAqua : .aqua)
            defer { window.contentView = nil }
            await store.openFolder(descendant)
            await waitForLayout(in: host) { store.browsePath == descendant && self.table(in: host)?.numberOfRows == 1 }
            let table = try XCTUnwrap(table(in: host))
            let scroll = try XCTUnwrap(table.enclosingScrollView)
            let viewport = scroll.convert(scroll.bounds, to: host)
            let draft = [descendant + (live ? "/small" : "/item")]
            store.selectedPaths = FilePathSet(draft)

            await DesktopTransport.shared.holdOverviewRead(live ? "directory" : "children")
            await store.openFolder(root)
            await DesktopTransport.shared.waitUntilHeld()
            await waitForLayout(in: host) { !table.isEnabled }
            XCTAssertFalse(table.isEnabled)
            XCTAssertFalse(table.isHiddenOrHasHiddenAncestor)
            XCTAssertEqual(table.numberOfRows, 1)
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), viewport)
            await DesktopTransport.shared.release()

            await waitForLayout(in: host) { table.isEnabled && table.numberOfRows == siblings.count + 1 }
            host.layoutSubtreeIfNeeded()
            XCTAssertTrue(table === self.table(in: host))
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), viewport)
            XCTAssertEqual(store.selectedPaths, FilePathSet(draft))
            try render(host, stage: "browse-ancestor-return-\(live ? "live-dark" : "recorded-light")")
            let row = table.selectedRow
            if row < 0 {
                XCTFail("The returned ancestor did not highlight the branch containing the departed folder.")
            } else {
                XCTAssertTrue(table.visibleRect.contains(table.rect(ofRow: row)))
                XCTAssertEqual((table.view(atColumn: 0, row: row, makeIfNecessary: true) as? NativeFileCell)?.check.filePath, branch)
                let enter = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
                XCTAssertEqual(table.keyHandler?(enter), true)
                await waitForLayout(in: host) { store.browsePath == branch && table.numberOfRows == 1 }
                XCTAssertEqual(store.browsePath, branch)
                XCTAssertEqual(store.selectedPaths, FilePathSet(draft))
            }
            await store.stop()
        }
    }

    func testClearingAFileFilterReturnsToTheSameViewportAndDraft() async throws {
        let path = "/scan"
        let longName = "Board — Đặng Thị Ngọc Hân — \(String(repeating: "版本", count: 28)) — approved v12.pdf"
        let files = (0..<100).map { index in
            let name = index == 3 ? longName : "Delivery \(index).mov"
            let bytes = UInt64(200 - index) << 20
            return FileItem(path: path + "/" + name, name: name, kind: "file", alloc: bytes, bytes: bytes, files: 1, modified: 1)
        }
        for (mode, live, dark) in [(ExplorerMode.list, true, true), (.list, false, false), (.files, true, false)] {
            await DesktopTransport.shared.reset()
            await DesktopTransport.shared.listDirectory(path, items: files)
            let store = try fixture(path: path)
            if !live { store.engineCapabilities = [] }
            store.section = .explore
            let suite = "ebb.browse-file-filter-viewport." + UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defaults.set(mode.rawValue, forKey: "explore.mode")
            defer { defaults.removePersistentDomain(forName: suite) }
            let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).defaultAppStorage(defaults),
                size: CGSize(width: dark ? 1200 : 1380, height: dark ? 740 : 900))
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            defer { window.contentView = nil }
            await waitForLayout(in: host) { self.table(in: host)?.numberOfRows == files.count }
            let table = try XCTUnwrap(table(in: host))
            XCTAssertEqual(table.numberOfRows, files.count)
            let scroll = try XCTUnwrap(table.enclosingScrollView)
            let frame = scroll.convert(scroll.bounds, to: host)
            let draft = files[67].path
            store.selectedPaths = [draft]
            table.scrollRowToVisible(67)
            scroll.reflectScrolledClipView(scroll.contentView)
            let position = scroll.contentView.bounds.minY
            XCTAssertGreaterThan(position, 500)

            if mode == .list && live { await DesktopTransport.shared.holdOverviewRead("directory") }
            store.exploreState.setFileFilter("Board", at: path)
            if mode == .list && live {
                await DesktopTransport.shared.waitUntilHeld()
                host.layoutSubtreeIfNeeded()
                XCTAssertFalse(table.isEnabled)
                XCTAssertEqual(scroll.contentView.bounds.minY, position, accuracy: 1)
                XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frame)
                await DesktopTransport.shared.release()
            }

            await waitForLayout(in: host) { table.numberOfRows == 1 && table.isEnabled }
            XCTAssertEqual(table.numberOfRows, 1)
            XCTAssertEqual((table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? NativeFileCell)?.check.filePath, files[3].path)
            XCTAssertEqual(scroll.contentView.bounds.minY, 0, accuracy: 1)

            store.exploreState.setFileFilter("Missing filename", at: path)
            await waitForLayout(in: host) { table.numberOfRows == 0 && table.isEnabled }
            XCTAssertEqual(table.numberOfRows, 0)
            store.exploreState.setFileFilter("", at: path)
            await waitForLayout(in: host) { table.numberOfRows == files.count && table.isEnabled }
            XCTAssertTrue(table === self.table(in: host))
            XCTAssertEqual(table.numberOfRows, files.count)
            XCTAssertEqual(scroll.contentView.bounds.minY, position, accuracy: 1, mode.rawValue)
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frame)
            XCTAssertEqual(store.selectedPaths, [draft])
            await store.stop()
        }
    }

    private func table(in host: NSView) -> NativeFileTableView? {
        AppLibraryFixture.views(host).compactMap { $0 as? NativeFileTableView }.first
    }

    private func waitForLayout(in host: NSView, until ready: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(3)
        repeat {
            host.layoutSubtreeIfNeeded()
            if ready() { return }
            try? await Task.sleep(for: .milliseconds(10))
        } while ContinuousClock.now < deadline
    }

    private func panelEdges(in host: NSView) throws -> [CGFloat] {
        let footer = host.bounds.height - 36
        return try [(112.0, 90.0), (footer - 76.0, 16.0), (footer - 1.0, 3.0)]
            .map { y, height in
                try RenderedViewPixels.firstInkRow(in: host, topRect: CGRect(x: host.bounds.midX + 120, y: y, width: 10, height: height), contrast: 0.03)
            }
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
        var content = try RenderedViewText.frames(in: host, labels: ["Contents", "Folder details", "Reading folder", "No scan yet"], region: pane)
        if let details = content["Folder details"] {
            // The color change from disabled to ready changes Vision's leading
            // box by a few points. Compare the text's painted trailing edge.
            let right = try XCTUnwrap(RenderedHeadingPixels.trailingEdges(in: host, headings: [details], minimumContrast: 0.12).first)
            let top = try XCTUnwrap(RenderedHeadingPixels.topEdges(in: host, headings: [details], minimumContrast: 0.12).first)
            content["Folder details"] = CGRect(origin: CGPoint(x: right, y: top), size: details.size)
        }
        return header.merging(content) { first, _ in first }
    }

    private func render(_ host: NSView, stage: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_BROWSE_ENTRY_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent(stage + ".png"))
    }
}
