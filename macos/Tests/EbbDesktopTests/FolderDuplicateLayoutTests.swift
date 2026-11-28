import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class FolderDuplicateLayoutTests: XCTestCase {
    func testFolderChoiceIsVisibleBeforeAnyDiskScanWithoutAnOuterScroll() async throws {
        let store = try OverviewFixture.store()
        store.status = nil; store.section = .duplicates
        store.engineCapabilities = ["independent-folder-duplicates-v1"]
        for dark in [false, true] {
            let (host, window) = mount(store, width: 1112, dark: dark)
            defer { window.contentView = nil }
            let labels = try RenderedViewText.frames(in: host, labels: ["Choose a folder", "Find identical files"])
            XCTAssertNotNil(labels["Choose a folder"])
            XCTAssertNotNil(labels["Find identical files"])
            XCTAssertTrue(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.isEmpty)
            try render(host, name: "folder-empty-\(dark ? "dark" : "light")")
        }
        await store.stop()
    }

    func testMountedRootOffersBothSearchRoutesAtDefaultWindowSize() async throws {
        let root = "/Volumes/Field Archive"
        let client = FolderDuplicateFixtureClient(mountedRoot: root)
        let store = try OverviewFixture.store()
        store.status = nil; store.section = .duplicates
        store.engineCapabilities = ["independent-folder-duplicates-v1"]
        store.duplicateChoices.chooseIndependentFolder(root)
        addTeardownBlock { await store.stop() }
        let request = FolderDuplicatesRequest(path: root, minSize: 10_000_000)
        await store.folderDuplicateSearch.search(request, client: client).value
        XCTAssertTrue(store.duplicateNeedsSubfolder)
        XCTAssertNil(store.folderDuplicateSearch.phase.ready)
        XCTAssertNil(store.duplicateSearchActions(minimum: 10).primary)
        let retired = await client.cancelledIDs()
        XCTAssertEqual(retired, [request.id])

        for dark in [false, true] {
            let (host, window) = mount(store, width: 1112, dark: dark)
            defer { window.contentView = nil }
            let labels = ["Choose a folder on this disk", "Choose folder", "Choose disk to scan"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            let title = try XCTUnwrap(frames[labels[0]])
            let chooseFolder = try XCTUnwrap(frames[labels[1]])
            let chooseDisk = try XCTUnwrap(frames[labels[2]])
            if host.isFlipped { XCTAssertGreaterThan(chooseFolder.minY, title.maxY) }
            else { XCTAssertLessThan(chooseFolder.maxY, title.minY) }
            XCTAssertEqual(chooseFolder.midY, chooseDisk.midY, accuracy: 1)
            XCTAssertLessThan(chooseFolder.maxX, chooseDisk.minX)
            XCTAssertTrue(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.isEmpty)
            try render(host, name: "folder-mounted-root-\(dark ? "dark" : "light")")
        }

        await store.folderDuplicateSearch.stop()
        store.duplicateChoices.chooseIndependentFolder(root + "/Media")
        XCTAssertFalse(store.duplicateNeedsSubfolder)
        XCTAssertNotNil(store.duplicateSearchActions(minimum: 10).primary)
    }

    func testRecheckAndExpiryRetainComparisonGeometryWithLongFolderNames() async throws {
        for width in [1112.0, 1292.0] {
            for dark in [false, true] {
                let store = try OverviewFixture.store(), client = FolderDuplicateFixtureClient()
                store.section = .duplicates
                store.engineCapabilities = ["independent-folder-duplicates-v1", "independent-folder-duplicate-removal-v1"]
                let root = "/SampleDisk/Customer projects/Photographs from İstanbul and 東京 — original collection"
                store.duplicateChoices.independentFolder = root
                let request = FolderDuplicatesRequest(path: root, minSize: 10_000_000)
                await store.folderDuplicateSearch.search(request, client: client).value
                let (host, window) = mount(store, width: width, dark: dark)
                defer { window.contentView = nil }
                let outline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSOutlineView }.first)
                let scroll = try XCTUnwrap(outline.enclosingScrollView)
                let initial = scroll.convert(scroll.bounds, to: host)
                XCTAssertGreaterThan(initial.height, 100)
                let top = try RenderedViewText.frames(in: host, labels: ["Use disk scan", "All files", "Search again"])
                XCTAssertNotNil(top["Use disk scan"]); XCTAssertNotNil(top["All files"]); XCTAssertNotNil(top["Search again"])
                if width == 1112 { try render(host, name: "folder-ready-\(dark ? "dark" : "light")") }
                await client.holdStart()
                let recheck = store.folderDuplicateSearch.search(.init(path: root, minSize: 10_000_000), client: client)
                await client.waitForStarts(2)
                host.layoutSubtreeIfNeeded()
                XCTAssertEqual(scroll.convert(scroll.bounds, to: host), initial, "Search progress must not move the comparison")
                let progress = try RenderedViewText.frames(in: host, labels: ["Opening folder", "Stop search"])
                XCTAssertNotNil(progress["Opening folder"]); XCTAssertNotNil(progress["Stop search"])
                if width == 1112 { try render(host, name: "folder-checking-\(dark ? "dark" : "light")") }
                await client.releaseStart(); await recheck.value
                store.folderDuplicateSearch.invalidate()
                host.layoutSubtreeIfNeeded()
                let currentOutline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSOutlineView }.first)
                let currentScroll = try XCTUnwrap(currentOutline.enclosingScrollView)
                XCTAssertEqual(currentScroll.convert(currentScroll.bounds, to: host), initial)
                XCTAssertNil(store.folderDuplicateSearch.phase.ready)
                let earlier = try RenderedViewText.frames(in: host, labels: ["Earlier matches", "Search this folder again", "Search again"])
                XCTAssertNotNil(earlier["Earlier matches"])
                XCTAssertNotNil(earlier["Search this folder again"])
                XCTAssertNotNil(earlier["Search again"])
                if width == 1112 { try render(host, name: "folder-expired-\(dark ? "dark" : "light")") }
                await store.stop()
            }
        }
    }

    func testUnmountOffersFolderChoiceAndKeepsTheNativeComparisonInPlace() async throws {
        for dark in [false, true] {
            let store = try OverviewFixture.store()
            let client = FolderDuplicateFixtureClient()
            let mountPath = "/Volumes/Field Archive"
            let root = mountPath + "/Media"
            let notifications = NotificationCenter()
            store.observeStorageVolumes(notifications)
            store.section = .duplicates
            store.engineCapabilities = ["independent-folder-duplicates-v1", "independent-folder-duplicate-removal-v1"]
            store.duplicateChoices.independentFolder = root
            await store.folderDuplicateSearch.search(.init(path: root, minSize: 10_000_000), client: client).value
            addTeardownBlock { await store.stop() }
            let (host, window) = mount(store, width: 1112, dark: dark)
            defer { window.contentView = nil }
            let outline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSOutlineView }.first)
            let scroll = try XCTUnwrap(outline.enclosingScrollView)
            let visibleFrame = scroll.convert(scroll.bounds, to: host)
            let appearance = dark ? "dark" : "light"
            try render(host, name: "folder-unmount-ready-\(appearance)")

            let retired = expectation(description: "Folder search owner retired")
            let observer = store.folderDuplicateSearch.$phase.sink { phase in
                if case .stopped = phase { retired.fulfill() }
            }
            notifications.post(name: NSWorkspace.didUnmountNotification, object: nil,
                               userInfo: [NSWorkspace.volumeURLUserInfoKey: URL(fileURLWithPath: mountPath)])
            await fulfillment(of: [retired], timeout: 2)
            observer.cancel()
            host.layoutSubtreeIfNeeded()

            let labels = ["Search folder disconnected", "Choose folder", "Earlier matches", "2 identical copies"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(frames[label], label) }
            XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === outline })
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), visibleFrame)
            XCTAssertFalse(store.working)
            XCTAssertNil(store.duplicateSearchActions(minimum: 10).primary)
            try render(host, name: "folder-unmount-recorded-\(appearance)")
        }
    }

    private func mount(_ store: EbbStore, width: Double, dark: Bool) -> (NSHostingView<some View>, NSWindow) {
        let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store).buttonStyle(EbbButtonStyle())
            .environment(\.colorScheme, dark ? .dark : .light).background(EbbTheme.paper), size: CGSize(width: width, height: 704))
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        host.layoutSubtreeIfNeeded()
        return (host, window)
    }

    private func render(_ host: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_DUPLICATE_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
