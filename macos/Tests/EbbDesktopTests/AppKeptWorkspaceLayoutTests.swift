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
        let changes = [AppReviewLocation(path: files[0].path, reason: "The latest check did not list this location.")]
        func workspace(_ page: AppInspectionEvidencePage? = nil) -> AnyView {
            AnyView(AppInspectionDetailSurface(keptReport: page == nil ? nil : report, evidencePage: page,
                clearedSelections: changes, isCurrent: true, onClose: {}) {
                AppFilesOutline(inventory: inventory, selection: binding, reveal: { _ in })
            }.frame(width: size.width, height: size.height))
        }

        let host = NSHostingView(rootView: workspace())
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

        for page: AppInspectionEvidencePage in [.files, .selectionChanges] {
            host.rootView = workspace(page)
            host.layoutSubtreeIfNeeded()
            XCTAssertFalse(coordinator.selectionEnabled)
            if page == .files {
                XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 is NativeFileTableView && $0 !== outline })
            } else {
                let labels = ["Back to files", "Selections cleared", changes[0].path, changes[0].reason, "Copy location"]
                let frames = try RenderedViewText.frames(in: host, labels: labels)
                for label in labels { XCTAssertNotNil(frames[label], label) }
            }
            coordinator.toggleCurrent()
            XCTAssertEqual(selection, inventory.initialSelection)

            host.rootView = workspace()
            host.layoutSubtreeIfNeeded()

            XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === outline })
            XCTAssertTrue(coordinator.selectionEnabled)
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frame)
            XCTAssertEqual(scroll.contentView.bounds.minY, position, accuracy: 1)
            XCTAssertEqual(outline.selectedRow, 16)
            XCTAssertEqual(selection, inventory.initialSelection)
        }
    }

    func testChangesFitTheNarrowLeftBehindPaneWithLongLocations() throws {
        let directory = "/OwnedFixture/Library/Application Support/Northwind Studio 編集・記録/Shared Production Workspace"
        let first = AppReviewLocation(path: directory + "/Customer Archive/Harbor Shared Settings.plist",
                                      reason: "Another installed copy uses this location.")
        let second = AppReviewLocation(path: directory + "/Internal Archive/Harbor Shared Settings.plist",
                                       reason: "The latest check did not list this location.")
        for scheme in [ColorScheme.light, .dark] {
            let size = CGSize(width: 569, height: 540)
            let (host, window) = AppLibraryFixture.mount(PlanKeptLocationsView(appLocations: [first, second],
                mode: .selectionChanges, onClose: {}).environment(\.colorScheme, scheme), size: size,
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let search = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first)
            let searchFrame = host.convert(search.bounds, from: search)
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory)
                    .appendingPathComponent("app-selection-changes-\(scheme == .dark ? "dark" : "light").png"))
            }
            let controls = ["Back to files", "Selections cleared", "2 locations"]
            let header = CGRect(x: 0, y: host.isFlipped ? 0 : size.height - 46, width: searchFrame.minX.rounded(.down), height: 46)
            let headerFrames = try RenderedViewText.frames(in: host, labels: controls, region: header)
            for control in controls { XCTAssertTrue(header.contains(try XCTUnwrap(headerFrames[control], control))) }
            XCTAssertTrue(host.bounds.contains(searchFrame))
            let labels = ["Customer Archive", "Internal Archive", first.reason, second.reason]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label)), label) }
        }
    }

    func testSelectionChangesKeepSearchAndCountsInPlaceAtTheInspectionLimit() throws {
        let locations = (0..<513).map { index in
            AppReviewLocation(path: "/OwnedFixture/Library/Preferences/ByHost/org.fixture.Harbor.\(index).plist",
                              reason: index < 256 ? "Another installed copy uses this location." : "The latest check did not list this location.")
        }
        let size = CGSize(width: 569, height: 540)
        let (host, window) = AppLibraryFixture.mount(PlanKeptLocationsView(appLocations: locations, mode: .selectionChanges, onClose: {}), size: size)
        defer { window.contentView = nil }
        let search = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first)
        let initial = host.convert(search.bounds, from: search)
        XCTAssertTrue(host.bounds.contains(initial))
        let action = try XCTUnwrap(search.action)
        let header = CGRect(x: 0, y: host.isFlipped ? 0 : size.height - 46, width: initial.minX.rounded(.down), height: 46)
        for (query, count) in [("", "513 locations"), ("installed copy", "256 of 513"), ("not present", "0 of 513")] {
            search.stringValue = query
            XCTAssertTrue(NSApp.sendAction(action, to: search.target, from: search))
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(host.convert(search.bounds, from: search), initial)
            let labels = ["Back to files", "Selections cleared", count]
            let frames = try RenderedViewText.frames(in: host, labels: labels, region: header)
            for label in labels { XCTAssertNotNil(frames[label], label) }
        }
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
