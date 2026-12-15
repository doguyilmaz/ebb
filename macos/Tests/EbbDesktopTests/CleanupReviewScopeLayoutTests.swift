import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class CleanupReviewScopeLayoutTests: XCTestCase {
    func testCleanupReviewActionsNameEachScopeWithoutMovingTheList() throws {
        for dark in [false, true] {
            let store = CleanupWorkspaceFixture.store(long: true)
            store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")),
                token: "cleanup-review-scope-fixture"))
            let root = "/scan"
            store.status = Status(version: "0.8.474", scan: .init(running: false),
                last: Meta(id: "owned-review-scan", time: "", root: root), defaultRoot: root,
                fullDiskAccess: true, access: .init(kind: "app"), askAvailable: false, sandboxed: true)
            store.acceptCleanupFindings(.init(findings: store.findings, scanId: "owned-review-scan"), includesIgnored: false)
            store.section = .findings
            store.pages.loadedSections.insert(.findings)
            store.revealDisplayedSectionIfReady()
            store.selectedFindings = ["cache-previews", "installers"]
            store.findingsState.safety = "regenerable"
            let selectedPaths: FilePathSet = [
                root + "/Client Deliveries/Arşiv 東京/Archive Studio.dmg",
                root + "/Earlier Deliveries/Archive Studio.dmg"
            ]

            for size in [WorkspaceWindowSizing.minimum, WorkspaceWindowSizing.preferred] {
                store.selectedPaths = []
                let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store)
                    .environment(\.colorScheme, dark ? .dark : .light), size: size,
                    appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
                defer { window.contentView = nil }
                let master = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? CleanupOutlineView }.first)
                let scroll = try XCTUnwrap(master.enclosingScrollView)
                let viewport = scroll.convert(scroll.bounds, to: host)
                let status = CGRect(x: 0, y: host.isFlipped ? size.height - 36 : 0, width: size.width, height: 36)
                let stamp = "\(dark ? "dark" : "light")-\(Int(size.width))"
                let initial = try RenderedViewText.frames(in: host, labels: ["Review all 2", "1 outside filter", "Review 2 selected"])
                XCTAssertNotNil(initial["Review all 2"])
                let impacts = ["Freed immediately", "Downloaded installers", "See all selected"]
                let impact = try RenderedViewText.frames(in: host, labels: impacts, retryMissing: true)
                for label in impacts { XCTAssertNotNil(impact[label], label) }
                XCTAssertNotNil(initial["1 outside filter"])
                XCTAssertNil(initial["Review 2 selected"], "The status bar should not repeat the same review scope.")
                try render(host, name: stamp + "-cleanup")

                store.selectedPaths = selectedPaths
                host.layoutSubtreeIfNeeded()
                let mixed = try RenderedViewText.frames(in: host, labels: ["Review 2 cleanup items", "Review 4 selected"])
                let global = try RenderedViewText.frames(in: host,
                    labels: ["Review all 4 selected", "2 Browse items", "2 cleanup items"], region: status)
                XCTAssertNotNil(mixed["Review 2 cleanup items"])
                XCTAssertNil(mixed["Review 4 selected"])
                let sharedButton = try XCTUnwrap(global["Review all 4 selected"])
                let browseScope = try XCTUnwrap(global["2 Browse items"])
                let cleanupScope = try XCTUnwrap(global["2 cleanup items"])
                XCTAssertLessThan(browseScope.maxX, cleanupScope.minX)
                XCTAssertLessThan(cleanupScope.midX, sharedButton.midX)
                XCTAssertEqual(cleanupScope.midY, sharedButton.midY, accuracy: 3)
                XCTAssertTrue(status.contains(cleanupScope))
                XCTAssertTrue(status.contains(sharedButton))
                XCTAssertTrue(master === AppLibraryFixture.views(host).compactMap { $0 as? CleanupOutlineView }.first)
                XCTAssertEqual(scroll.convert(scroll.bounds, to: host), viewport)
                XCTAssertEqual(store.selectedFindings, ["cache-previews", "installers"])
                XCTAssertEqual(store.selectedPaths, selectedPaths)
                try render(host, name: stamp + "-mixed")

                store.selectedFindings.removeAll()
                host.layoutSubtreeIfNeeded()
                let browseOnly = try RenderedViewText.frames(in: host, labels: ["Review 2 Browse items", "Review all 4 selected"], region: status)
                XCTAssertNotNil(browseOnly["Review 2 Browse items"])
                XCTAssertNil(browseOnly["Review all 4 selected"])
                XCTAssertEqual(store.selectedPaths, selectedPaths)
                store.selectedFindings = ["cache-previews", "installers"]
            }
        }
    }

    private func render(_ view: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_CLEANUP_SCOPE_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let image = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try image.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
