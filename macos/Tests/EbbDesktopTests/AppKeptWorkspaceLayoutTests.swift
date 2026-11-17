import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppKeptWorkspaceLayoutTests: XCTestCase {
    func testReturningFromKeptPreservesTheMountedFileList() throws {
        let app = ApplicationMetadata(name: "Harbor Studio", bundleId: "org.fixture.Harbor", path: "/OwnedFixture/Applications/Harbor Studio.app")
        let appLocation = ApplicationInspectionLocation(path: app.path, role: "application", state: "measured", bytes: 4096, alloc: 4096)
        let files = (0..<40).map { index in
            ApplicationInspectionLocation(path: "/OwnedFixture/Library/Caches/org.fixture.Harbor-\(index)", relation: "identifier", role: "data", state: "measured", bytes: 4096, alloc: 4096)
        }
        let kept = ApplicationInspectionLocation(path: "/OwnedFixture/Library/Group Containers/group.org.fixture.Harbor", relation: "entitlement", shared: true, role: "data", state: "kept", reason: "Used by another app")
        let report = ApplicationInspectionReport(application: app, locations: [appLocation, kept] + files, complete: true)
        let inventory = AppFileInventory(report: report)
        var selection = inventory.initialSelection
        let binding = Binding(get: { selection }, set: { selection = $0 })
        let size = CGSize(width: 610, height: 540)
        func workspace(showingKept: Bool) -> AnyView {
            AnyView(AppInspectionDetailSurface(keptReport: showingKept ? report : nil, isCurrent: true, onClose: {}) {
                AppFilesOutline(inventory: inventory, selection: binding, reveal: { _ in })
            }.frame(width: size.width, height: size.height))
        }

        let host = NSHostingView(rootView: workspace(showingKept: false))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()
        let outline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? AppFilesOutlineView }.first)
        let coordinator = try XCTUnwrap(outline.dataSource as? AppFilesOutlineCoordinator)
        let scroll = try XCTUnwrap(outline.enclosingScrollView)
        XCTAssertGreaterThan(outline.numberOfRows, 20)
        outline.selectRowIndexes(IndexSet(integer: 16), byExtendingSelection: false)
        outline.scrollRowToVisible(16)
        let position = scroll.contentView.bounds.minY
        let frame = scroll.convert(scroll.bounds, to: host)
        XCTAssertGreaterThan(position, 0)

        host.rootView = workspace(showingKept: true)
        host.layoutSubtreeIfNeeded()
        XCTAssertFalse(coordinator.selectionEnabled)
        XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 is NativeFileTableView && $0 !== outline })
        coordinator.toggleCurrent()
        XCTAssertEqual(selection, inventory.initialSelection)

        host.rootView = workspace(showingKept: false)
        host.layoutSubtreeIfNeeded()

        XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === outline })
        XCTAssertTrue(coordinator.selectionEnabled)
        XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frame)
        XCTAssertEqual(scroll.contentView.bounds.minY, position, accuracy: 1)
        XCTAssertEqual(outline.selectedRow, 16)
        XCTAssertEqual(selection, inventory.initialSelection)
    }

    func testEmbeddedHistoryUsesTheAvailablePaneWithoutOverflow() throws {
        let app = ApplicationMetadata(name: "Harbor Studio", bundleId: "org.fixture.Harbor", path: "/OwnedFixture/Applications/Harbor Studio.app")
        let directory = "/OwnedFixture/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments"
        let locations = ["sfl2", "sfl3", "sfl4"].map {
            ApplicationInspectionLocation(path: directory + "/org.fixture.Harbor." + $0, relation: "recent-documents", shared: true, role: "data", state: "kept", reason: "Another installed copy may use this history.")
        }
        let report = ApplicationInspectionReport(application: app, locations: locations, complete: true)
        for width in [610.0, 781.0] {
            for height in [540.0, 704.0] {
                for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                    let size = CGSize(width: width, height: height)
                    let (host, window) = AppLibraryFixture.mount(AppInspectionKeptFiles(report: report, onClose: {})
                        .environment(\.colorScheme, scheme), size: size)
                    window.appearance = NSAppearance(named: name == "light" ? .aqua : .darkAqua)
                    defer { window.contentView = nil }
                    host.layoutSubtreeIfNeeded()
                    XCTAssertEqual(host.bounds.size, size)
                    let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NativeFileTableView }.first)
                    XCTAssertEqual(table.numberOfRows, 3)
                    for scroll in AppLibraryFixture.views(host).compactMap({ $0 as? NSScrollView }) {
                        XCTAssertTrue(host.bounds.contains(scroll.convert(scroll.bounds, to: host)))
                        XCTAssertEqual(scroll.scrollerStyle, .overlay)
                        XCTAssertLessThanOrEqual(scroll.documentView?.bounds.width ?? 0, scroll.contentSize.width + 1)
                    }
                    let labels = ["App files", "Kept on your Mac", "Why it stays", "Recent document history", "These files are excluded"]
                    let painted = try RenderedViewText.frames(in: host, labels: labels)
                    for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(painted[label], "\(label), \(size), \(name)"))) }
                    if height == 704 {
                        let details = try RenderedViewText.frames(in: host, labels: ["If removed", "Location", "saved shortcuts"])
                        for label in ["If removed", "Location", "saved shortcuts"] {
                            XCTAssertNotNil(details[label], "The normal pane should show the short explanation and location: \(label)")
                        }
                    }
                    if let directory = ProcessInfo.processInfo.environment["EBB_KEPT_WORKSPACE_RENDER_DIR"] {
                        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("kept-\(Int(width))-\(Int(height))-\(name).png"))
                    }
                }
            }
        }
    }
}
