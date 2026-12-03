import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ExploreFolderListLayoutTests: XCTestCase {
    func testNativeContentsControlsActOnTheirExactRowAndLinkKeyboardFocus() throws {
        let slice = try DiskMapHoverTestFixture.slice()
        let store = try OverviewFixture.store(slice: slice)
        store.section = .explore
        store.slice = slice
        let (host, window) = AppLibraryFixture.mount(ExploreView(store: store), size: CGSize(width: 1112, height: 704))
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()
        let controls = AppLibraryFixture.views(host).compactMap { $0 as? ExploreContentsButton }
        let filePath = "/SampleDisk/Shared.dat"
        let checkbox = try XCTUnwrap(controls.first { $0.accessibilityLabel() == "Select Shared.dat" })
        let file = try XCTUnwrap(controls.first { $0.accessibilityLabel()?.hasPrefix("Shared.dat,") == true })
        XCTAssertTrue(window.makeFirstResponder(file))
        XCTAssertEqual(store.exploreState.mapHover.current?.item.path, filePath)
        XCTAssertTrue(store.exploreState.mapHover.current?.fromKeyboard == true)
        XCTAssertTrue(store.selectedPaths.isEmpty)

        checkbox.performClick(nil)
        XCTAssertEqual(store.selectedPaths, [filePath])
        checkbox.performClick(nil)
        XCTAssertTrue(store.selectedPaths.isEmpty)
        file.performClick(nil)
        XCTAssertEqual(store.exploreState.detailTarget?.path, filePath)
        XCTAssertEqual(store.exploreState.detailTarget?.layout, .file)

        // Cancel the old controls as soon as their owning folder changes.
        store.slice = try OverviewFixture.map(at: "/SampleDisk/Projects")
        XCTAssertNil(store.exploreState.mapHover.current)
        store.exploreState.detailTarget = nil
        checkbox.performClick(nil)
        file.performClick(nil)
        XCTAssertTrue(store.selectedPaths.isEmpty)
        XCTAssertNil(store.exploreState.detailTarget)
    }

    func testLongContentsTitleUsesItsSecondLineAndKeepsTheFullPathOnTheButton() throws {
        let title = "Değişiklik kaydı — çok uzun bir arşiv ve dosya karşılaştırma sonucu.pdf"
        let json = try JSONSerialization.data(withJSONObject: [
            "path": "/SampleDisk", "root": [
                "id": 0, "name": "SampleDisk", "kind": 0, "alloc": 1024, "unique": 1024, "files": 1,
                "children": [["id": 1, "name": title, "kind": 1, "alloc": 1024, "unique": 1024, "files": 1]]
            ] as [String: Any]
        ])
        let slice = try JSONDecoder().decode(DiskSlice.self, from: json)
        let store = try OverviewFixture.store(slice: slice)
        store.section = .explore
        store.slice = slice
        let (host, window) = AppLibraryFixture.mount(ExploreView(store: store), size: CGSize(width: 1112, height: 704))
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()
        let views = AppLibraryFixture.views(host)
        let label = try XCTUnwrap(views.compactMap { $0 as? NSTextField }.first { $0.stringValue == title })
        let cell = try XCTUnwrap(label.cell)
        XCTAssertGreaterThan(label.bounds.height, 30)
        XCTAssertGreaterThan(cell.cellSize(forBounds: label.bounds).height, 30)
        let button = try XCTUnwrap(views.compactMap { $0 as? ExploreContentsButton }
            .first { $0.accessibilityLabel()?.hasPrefix(title + ",") == true })
        XCTAssertEqual(button.toolTip, "/SampleDisk/" + title)
    }

    func testResizeWrapsOnlyTitlesThatNeedTheSecondLine() async throws {
        let title = try XCTUnwrap((10...34).map { String(repeating: "m", count: $0) + ".pdf" }.first {
            let width = ($0 as NSString).size(withAttributes: [.font: ExploreContentsCell.titleFont]).width
            return (177...188).contains(width)
        })
        let short = "Notes.md", lineBreak = "Before\nAfter.pdf"
        let entries = [title, short, lineBreak].enumerated().map { index, name in
            ["id": index + 1, "name": name, "kind": 1, "alloc": 1024, "unique": 1024, "files": 1] as [String: Any]
        }
        let data = try JSONSerialization.data(withJSONObject: ["path": "/SampleDisk", "root": [
            "id": 0, "name": "SampleDisk", "kind": 0, "alloc": 3072, "unique": 3072, "files": 3, "children": entries
        ] as [String: Any]])
        let slice = try JSONDecoder().decode(DiskSlice.self, from: data)
        let store = try OverviewFixture.store(slice: slice)
        store.slice = slice
        let frame = CGRect(x: 0, y: 0, width: 320, height: 440)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: ScrollHarness(store: store))
        host.frame = frame
        window.contentView = host
        defer { window.contentView = nil }

        func heights(at width: CGFloat) async throws -> [CGFloat] {
            window.setContentSize(CGSize(width: width, height: frame.height))
            window.layoutIfNeeded()
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            host.layoutSubtreeIfNeeded()
            let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first)
            let scroll = try XCTUnwrap(table.enclosingScrollView)
            let column = try XCTUnwrap(table.tableColumns.first)
            XCTAssertEqual(host.bounds.width, width)
            XCTAssertEqual(table.bounds.width, scroll.contentSize.width)
            XCTAssertEqual(column.width, scroll.contentSize.width)
            return try [title, short, lineBreak].map { title in
                let label = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTextField }
                    .first { $0.stringValue == title })
                return label.bounds.height
            }
        }
        let wide = try await heights(at: 320)
        let narrow = try await heights(at: 292)
        let restored = try await heights(at: 320)
        XCTAssertEqual(wide, [20, 20, 38])
        XCTAssertEqual(narrow, [38, 20, 38])
        XCTAssertEqual(restored, wide)
    }

    func testResizingContentsKeepsTheFileAtTheTopOfTheViewport() async throws {
        let entries = (1...249).map { index in
            ["id": index, "name": "Render asset with original camera footage \(index).mov", "kind": 1,
             "alloc": 1000, "unique": 1000, "files": 1] as [String: Any]
        }
        let data = try JSONSerialization.data(withJSONObject: ["path": "/SampleDisk", "root": [
            "id": 0, "name": "SampleDisk", "kind": 0, "alloc": 249000, "unique": 249000,
            "files": 249, "children": entries
        ] as [String: Any]])
        let slice = try JSONDecoder().decode(DiskSlice.self, from: data)
        let store = try OverviewFixture.store(slice: slice)
        store.slice = slice
        let frame = CGRect(x: 0, y: 0, width: 520, height: 440)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: ScrollHarness(store: store))
        host.frame = frame
        window.contentView = host
        defer { window.contentView = nil }

        func resize(to width: CGFloat) async {
            window.setContentSize(CGSize(width: width, height: 440))
            window.layoutIfNeeded()
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            host.layoutSubtreeIfNeeded()
        }

        let row = 120
        await resize(to: 520)
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first)
        let scroll = try XCTUnwrap(table.enclosingScrollView)
        XCTAssertEqual(table.numberOfRows, entries.count)
        let original = table.rect(ofRow: row)
        let offset: CGFloat = 12
        scroll.contentView.scroll(to: CGPoint(x: 0, y: original.minY + offset))
        scroll.reflectScrolledClipView(scroll.contentView)
        XCTAssertEqual(scroll.documentVisibleRect.minY, original.minY + offset, accuracy: 1)

        await resize(to: 292)
        let wrapped = table.rect(ofRow: row)
        XCTAssertGreaterThan(wrapped.height, original.height)
        XCTAssertEqual(scroll.documentVisibleRect.minY, wrapped.minY + offset, accuracy: 1)

        await resize(to: 520)
        XCTAssertEqual(table.rect(ofRow: row), original)
        XCTAssertEqual(scroll.documentVisibleRect.minY, original.minY + offset, accuracy: 1)
    }

    func testOpeningAnotherMapKeepsEachFoldersOwnContentsSearch() async throws {
        let parent = try OverviewFixture.map(), path = parent.path + "/Projects"
        let child = try JSONDecoder().decode(DiskSlice.self, from: Data(#"""
        {"path":"/SampleDisk/Projects","root":{"id":12,"name":"Projects","kind":0,"alloc":4200000000,"unique":4200000000,"files":2,"children":[
        {"id":13,"name":"Drawing notes.txt","kind":1,"alloc":1200000000,"unique":1200000000,"files":1},
        {"id":14,"name":"Spec archive.zip","kind":1,"alloc":3000000000,"unique":3000000000,"files":1}]}}
        """#.utf8))
        let suite = "ebb.contents-folder-search." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(ExplorerMode.treemap.rawValue, forKey: "explore.mode")

        for dark in [false, true] {
            let store = try OverviewFixture.store()
            store.section = .explore
            store.slice = parent
            store.selectedPaths = [path]
            let view = ExploreView(store: store).defaultAppStorage(defaults).buttonStyle(EbbButtonStyle())
                .environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 1112, height: 704),
                appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }

            func field() throws -> NSSearchField {
                try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first)
            }
            func settle() async {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
                host.layoutSubtreeIfNeeded()
            }
            func type(_ text: String, in field: NSSearchField) throws {
                field.stringValue = text
                XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(field.action), to: field.target, from: field))
            }
            let parentField = try field()
            let oldAction = try XCTUnwrap(parentField.action), oldTarget = parentField.target
            let viewport = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
            let viewportFrame = viewport.convert(viewport.bounds, to: host)
            try type("Projects", in: parentField)
            await settle()
            store.pendingFolderPath = path
            await settle()
            XCTAssertTrue(try field() === parentField)
            XCTAssertEqual(parentField.stringValue, "Projects", "The retained parent still owns the search while loading")

            store.slice = child
            store.pendingFolderPath = nil
            await settle()
            if let directory = ProcessInfo.processInfo.environment["EBB_LANDING_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let name = "browse-folder-search-child-\(dark ? "dark" : "light").png"
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                    .write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
            }
            let childField = try field()
            XCTAssertEqual(childField.stringValue, "", "A new folder starts with an unfiltered list")
            let rows = try RenderedViewText.frames(in: host, labels: ["Drawing notes.txt", "Spec archive.zip"],
                region: CGRect(x: 718, y: 202, width: 366, height: 410))
            XCTAssertNotNil(rows["Drawing notes.txt"])
            XCTAssertNotNil(rows["Spec archive.zip"])
            XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === viewport })
            XCTAssertEqual(viewport.convert(viewport.bounds, to: host), viewportFrame)
            XCTAssertFalse(childField === parentField)
            XCTAssertNil(parentField.target)

            parentField.stringValue = "Retired query"
            _ = NSApp.sendAction(oldAction, to: oldTarget, from: parentField)
            await settle()
            XCTAssertEqual(childField.stringValue, "")
            try type("Spec", in: childField)
            await settle()
            store.slice = parent
            await settle()
            XCTAssertEqual(try field().stringValue, "Projects")
            store.slice = child
            await settle()
            XCTAssertEqual(try field().stringValue, "Spec")
            XCTAssertEqual(store.exploreState.fileFilter(at: path), "", "Contents editing leaves the file-list query alone")
            XCTAssertEqual(store.selectedPaths, [path])
        }
    }

    func testContentsRemembersEachFolderViewportAndStartsNewFoldersAtTheTop() async throws {
        let store = try OverviewFixture.store()
        let parent = "/SampleDisk", child = "/SampleDisk/Work"
        func folder(_ path: String) throws -> DiskSlice {
            let entries = (0..<249).map { ["id": $0 + 1, "name": "File \($0 + 1).bin", "kind": 1, "alloc": 1000, "unique": 1000, "files": 1] as [String: Any] }
            let node: [String: Any] = ["id": 0, "name": path, "kind": 0, "alloc": 249000, "unique": 249000, "files": 249, "children": entries]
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
        let table = try XCTUnwrap(contents.documentView as? NSTableView)
        XCTAssertEqual(table.numberOfRows, 249)
        var mountedRows = 0
        table.enumerateAvailableRowViews { _, _ in mountedRows += 1 }
        XCTAssertGreaterThan(mountedRows, 0)
        XCTAssertLessThan(mountedRows, 20, "The viewport should not host the offscreen rows")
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

        store.exploreState.setContentsFilter("File 2", at: parent)
        await settle()
        XCTAssertTrue(try scroll() === contents)
        XCTAssertEqual(clip.bounds.minY, 0, accuracy: 1, "Start each filter at its first result")
        clip.scroll(to: CGPoint(x: 0, y: 155)); contents.reflectScrolledClipView(clip)
        store.exploreState.setContentsFilter("No matching filename", at: parent)
        await settle()
        XCTAssertEqual(clip.bounds.minY, 0, accuracy: 1)
        store.exploreState.setContentsFilter("", at: parent)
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

    func testShowingNestedMapItemInContentsKeepsTheFilterAndTheDraft() async throws {
        let suite = "ebb.contents-from-map." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let folder = "Zulu Workshop"
        let tree = try DenseDiskMapFixture.slice(folders: (1...18).map { "Panel \($0)" } + [folder])
        let branch = tree.path + "/" + folder
        for mode in [ExplorerMode.treemap, .icicle] {
            let dark = mode == .icicle
            let store = try OverviewFixture.store(slice: tree)
            store.section = .explore
            store.slice = tree
            store.exploreState.folderOrder = .name
            let checked = tree.path + "/Panel 2"
            store.selectedPaths = [checked]
            defaults.set(mode.rawValue, forKey: "explore.mode")
            let content = EbbWorkspaceView(store: store).defaultAppStorage(defaults)
                .environment(\.colorScheme, dark ? .dark : .light)
            let (host, window) = AppLibraryFixture.mount(content, size: CGSize(width: 1112, height: 704),
                appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            func settle() async {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
                host.layoutSubtreeIfNeeded()
            }
            await settle()
            let map = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DiskMapNSView }.first)
            let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }
                .first { $0.accessibilityLabel() == "Map contents" })
            let scroll = try XCTUnwrap(table.enclosingScrollView)
            let initialFrame = scroll.convert(scroll.bounds, to: host)
            let nested = try XCTUnwrap(map.regions.firstIndex { $0.part.depth > 1 && $0.part.path.hasPrefix(branch + "/") })
            let action = DiskMapAction(generation: map.generation, item: map.regions[nested].part.hoverItem)
            let branchRow = table.numberOfRows - 1
            XCTAssertFalse(scroll.documentVisibleRect.intersects(table.rect(ofRow: branchRow)))
            map.highlight(nested, animated: false)
            XCTAssertFalse(scroll.documentVisibleRect.intersects(table.rect(ofRow: branchRow)))

            let builds = map.geometryBuilds
            map.locateContentsRow(action)
            await settle()
            XCTAssertTrue(scroll.documentVisibleRect.contains(table.rect(ofRow: branchRow)))
            XCTAssertEqual((window.firstResponder as? ExploreContentsButton)?.representedItem?.path, branch)
            XCTAssertEqual(store.exploreState.mapHover.current?.item.path, branch)
            XCTAssertEqual(map.geometryBuilds, builds)

            store.exploreState.setContentsFilter("Panel 1", at: tree.path)
            await settle()
            let matching = table.numberOfRows
            map.locateContentsRow(action)
            await settle()
            XCTAssertEqual(store.exploreState.contentsFilter(at: tree.path), "Panel 1")
            XCTAssertEqual(table.numberOfRows, matching + 1)
            XCTAssertEqual((window.firstResponder as? ExploreContentsButton)?.representedItem?.path, branch)
            let row = try XCTUnwrap(table.view(atColumn: 0, row: 0, makeIfNecessary: false))
            let labels = AppLibraryFixture.views(row).compactMap { ($0 as? NSButton)?.accessibilityLabel() }
            XCTAssertTrue(labels.contains { $0.contains("Outside filter") })
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), initialFrame)
            XCTAssertEqual(store.selectedPaths, [checked])
            XCTAssertEqual(store.browsePath, tree.path)
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_BROWSE_LOCATE_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let image = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                try image.write(to: URL(fileURLWithPath: directory).appendingPathComponent("located-\(mode.rawValue).png"))
            }

            store.exploreState.setContentsFilter("No matching branch", at: tree.path)
            await settle()
            XCTAssertNil(store.exploreState.contentsReveal)
            let empty = try RenderedViewText.frames(in: host, labels: ["No matches on this map"])
            XCTAssertNotNil(empty["No matches on this map"])

            store.expandedChart = .explorer
            await settle()
            let expanded = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DiskMapNSView }
                .first { $0 !== map && $0.isInteractive })
            let expandedPart = try XCTUnwrap(expanded.regions.first { $0.part.depth > 1 && $0.part.path.hasPrefix(branch + "/") }).part
            expanded.locateContentsRow(DiskMapAction(generation: expanded.generation, item: expandedPart.hoverItem))
            await settle()
            XCTAssertNil(store.expandedChart)
            XCTAssertEqual((window.firstResponder as? ExploreContentsButton)?.representedItem?.path, branch)
            XCTAssertEqual(store.exploreState.contentsFilter(at: tree.path), "No matching branch")
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), initialFrame)

            store.exploreState.setContentsFilter("", at: tree.path)
            await settle()
            map.setInteractive(false)
            map.locateContentsRow(action)
            XCTAssertNil(store.exploreState.contentsReveal)
        }
    }

    func testReturningFromADeepChartBranchRevealsItsContentsRow() async throws {
        let parent = "/SampleDisk"
        let branch = "Zürich Studio — Präsentationen und bearbeitete Projektarchive"
        let branchPath = parent + "/" + branch
        let childPath = branchPath + "/Raw captures"
        let ordinary = (1...27).map { index in
            ["id": index, "name": "Archive \(index).mov", "kind": 1, "alloc": 400_000_000,
             "unique": 400_000_000, "files": 1] as [String: Any]
        }
        let root: [String: Any] = ["id": 0, "name": "SampleDisk", "kind": 0,
            "alloc": 23_200_000_000 as UInt64, "unique": 23_200_000_000 as UInt64, "files": 29,
            "children": ordinary + [["id": 28, "name": branch, "kind": 0, "alloc": 12_000_000_000 as UInt64,
                                     "unique": 12_000_000_000 as UInt64, "files": 1],
                                    ["id": 29, "name": "zzz Export archive.zip", "kind": 1, "alloc": 400_000_000,
                                     "unique": 400_000_000, "files": 1]]]
        let parentTree = try JSONDecoder().decode(DiskSlice.self, from:
            JSONSerialization.data(withJSONObject: ["path": parent, "root": root]))
        let childTree = try OverviewFixture.map(at: childPath)
        let suite = "ebb.contents-ancestor." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let store = try OverviewFixture.store(slice: parentTree)
            store.section = .explore
            store.exploreState.folderOrder = .name
            store.slice = parentTree
            let checked = parent + "/Archive 2.mov"
            store.selectedPaths = [checked]
            defaults.set(mode.rawValue, forKey: "explore.mode")
            let view = EbbWorkspaceView(store: store).defaultAppStorage(defaults)
                .environment(\.colorScheme, mode == .treemap ? .dark : .light)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 1112, height: 704),
                appearance: NSAppearance(named: mode == .treemap ? .darkAqua : .aqua))
            defer { window.contentView = nil }

            func settle() async {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
                host.layoutSubtreeIfNeeded()
            }
            await settle()
            let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }
                .first { $0.accessibilityLabel() == "Map contents" })
            let scroll = try XCTUnwrap(table.enclosingScrollView)
            let viewport = scroll.convert(scroll.bounds, to: host)
            let map = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DiskMapNSView }.first)
            let mapFrame = map.convert(map.bounds, to: host)
            let branchIndex = 27
            XCTAssertEqual(table.numberOfRows, 29)
            XCTAssertFalse(scroll.documentVisibleRect.intersects(table.rect(ofRow: branchIndex)))

            for expanded in [false, true] {
                let sort = ContentsSort(order: .name, unique: false)
                store.exploreState.rememberContentsPosition(0, at: parent, sort: sort)
                store.slice = childTree
                if expanded { store.expandedChart = .explorer }
                await settle()
                store.pendingFolderPath = parent
                await settle()
                XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === scroll })
                XCTAssertEqual(scroll.convert(scroll.bounds, to: host), viewport)
                XCTAssertEqual(map.convert(map.bounds, to: host), mapFrame)
                XCTAssertEqual(map.configuration?.base, childPath)

                store.slice = parentTree
                store.pendingFolderPath = nil
                if expanded {
                    await settle()
                    XCTAssertEqual(store.expandedChart, .explorer)
                    store.expandedChart = nil
                }
                await settle()
                XCTAssertEqual(scroll.convert(scroll.bounds, to: host), viewport)
                var visible = scroll.documentVisibleRect.insetBy(dx: 0, dy: -1)
                visible.size.height -= scroll.contentInsets.bottom
                XCTAssertTrue(visible.contains(table.rect(ofRow: branchIndex)),
                    "\(mode.rawValue) · expanded \(expanded) should reveal the exact departing branch")
                let top = table.row(at: NSPoint(x: table.bounds.midX, y: scroll.documentVisibleRect.minY))
                if top >= 0 {
                    XCTAssertEqual(table.rect(ofRow: top).minY, scroll.documentVisibleRect.minY, accuracy: 1,
                        "A settled return should start with a readable row")
                }
                let row = table.view(atColumn: 0, row: branchIndex, makeIfNecessary: false)
                let open = row.flatMap { AppLibraryFixture.views($0).compactMap { $0 as? ExploreContentsButton }
                    .first { $0.toolTip == branchPath } }
                XCTAssertNotNil(open, "The visible two-line row retains the full folder path")
                XCTAssertEqual(store.selectedPaths, [checked])
                if !expanded {
                    let highlight = row.flatMap { AppLibraryFixture.views($0).compactMap { $0 as? DiskMapRowHighlightView }.first }
                    XCTAssertEqual(highlight?.representedItem?.path, branchPath)
                    XCTAssertTrue(highlight?.linkedHighlight == true)
                }
                if mode == .treemap && !expanded,
                   let directory = ProcessInfo.processInfo.environment["EBB_BROWSE_RETURN_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to:
                        URL(fileURLWithPath: directory).appendingPathComponent("browse-contents-return.png"))
                }
            }

            store.exploreState.setContentsFilter("Archive 2.mov", at: parent)
            store.slice = childTree
            await settle()
            store.slice = parentTree
            await settle()
            XCTAssertEqual(table.numberOfRows, 1)
            XCTAssertEqual(scroll.contentView.bounds.minY, 0, accuracy: 1)
            XCTAssertEqual(store.exploreState.contentsFilter(at: parent), "Archive 2.mov")

            store.exploreState.setContentsFilter("", at: parent)
            store.exploreState.rememberContentsPosition(0, at: parent, sort: .init(order: .name, unique: false))
            store.slice = childTree
            await settle()
            store.resultsRevision += 1
            await settle()
            store.slice = parentTree
            await settle()
            XCTAssertEqual(scroll.contentView.bounds.minY, 0, accuracy: 1, "A replacement scan has no departure branch")
            XCTAssertEqual(store.selectedPaths, [checked])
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

            store.exploreState.setContentsFilter("Q3 Board Deck — FINAL (revised) v12", at: "/SampleDisk")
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
