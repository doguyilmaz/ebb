import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
final class AppFileEvidenceWorkspaceTests: XCTestCase {
    func testRetiringTheEvidenceRestoresTheSameOutlineAndDraft() throws {
        let app = ApplicationMetadata(name: "Harbor Studio", bundleId: "org.fixture.Harbor", path: "/Owned/Applications/Harbor Studio.app")
        let path = "/Owned/Library/Containers/12345678-ABCD-1234-ABCD-123456789ABC"
        let metadata = ApplicationContainerMetadata(identifier: "org.fixture." + String(repeating: "HarborArchive.", count: 12) + "Studio",
                                                    metadataPath: path + "/.com.apple.containermanagerd.metadata.plist")
        let rows = [ApplicationInspectionLocation(path: app.path, role: "application", state: "measured", bytes: 100, alloc: 100),
                    ApplicationInspectionLocation(path: path, relation: "container-metadata", role: "data", state: "measured",
                                                  bytes: 30, alloc: 30, containerMetadata: metadata)] +
            (0..<30).map { index in
                ApplicationInspectionLocation(path: "/Owned/Library/Application Support/Harbor/file-\(index)", relation: "identifier",
                                              role: "data", state: "measured", bytes: 8, alloc: 8)
            }
        let report = ApplicationInspectionReport(application: app, locations: rows, complete: true)
        let initial = AppFileInventory(report: report)
        let checked: Set<String> = [app.path, path]
        var selection = checked
        let binding = Binding(get: { selection }, set: { selection = $0 })
        let size = CGSize(width: 610, height: 540)
        func workspace(_ inventory: AppFileInventory, isCurrent: Bool = true) -> AnyView {
            AnyView(AppFileEvidenceWorkspace(inventory: inventory, isCurrent: isCurrent) { covered, inspect, _ in
                AppFilesOutline(inventory: inventory, selection: binding, reveal: { _ in }, covered: covered, inspect: inspect)
            }.frame(width: size.width, height: size.height))
        }
        let host = NSHostingView(rootView: workspace(initial))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()
        let outline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? AppFilesOutlineView }.first)
        let coordinator = try XCTUnwrap(outline.dataSource as? AppFilesOutlineCoordinator)
        let scroll = try XCTUnwrap(outline.enclosingScrollView)
        let row = try XCTUnwrap((0..<outline.numberOfRows).first { (outline.item(atRow: $0) as? AppFileNode)?.path == path })
        outline.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        outline.scrollRowToVisible(row)
        let position = scroll.contentView.bounds.minY
        let frame = scroll.convert(scroll.bounds, to: host)
        XCTAssertGreaterThan(position, 0)

        coordinator.inspectCurrent()
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(scroll.isHidden)
        XCTAssertFalse(coordinator.selectionEnabled)
        let labels = ["App files", "File details", "Copy location", "Container identity match", "Available for review",
                      "If removed", "documents and settings", "Recorded identifier", "Identity metadata"]
        let painted = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(painted[label], label))) }
        let effect = try XCTUnwrap(painted["documents and settings"])
        let relationship = try XCTUnwrap(painted["Container identity match"])
        if host.isFlipped { XCTAssertLessThan(effect.maxY, relationship.minY) }
        else { XCTAssertGreaterThan(effect.minY, relationship.maxY) }
        coordinator.toggleCurrent()
        XCTAssertEqual(selection, checked)

        host.rootView = workspace(initial, isCurrent: false)
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(scroll.isHidden, "The same earlier evidence can still be read while it is refreshed")
        XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["Read-only results"])["Read-only results"])

        host.rootView = workspace(AppFileInventory(report: report))
        host.layoutSubtreeIfNeeded()
        XCTAssertFalse(scroll.isHidden, "A replacement report must retire old evidence even at the same path")
        XCTAssertTrue(coordinator.selectionEnabled)
        XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === outline })
        XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frame)
        XCTAssertEqual(scroll.contentView.bounds.minY, position, accuracy: 1)
        XCTAssertEqual((outline.item(atRow: outline.selectedRow) as? AppFileNode)?.path, path)
        XCTAssertEqual(selection, checked)
    }

    func testHelpersBlockTheOutlineAndRetireWhenTheAppChanges() async throws {
        let app = ApplicationMetadata(name: "Harbor Studio", bundleId: "org.fixture.Harbor", path: "/Owned/Harbor Studio.app")
        let configuration = BackgroundItem(path: "/Owned/Library/LaunchAgents/org.fixture.helper.plist", label: "org.fixture.helper",
                                           executable: app.path + "/Contents/MacOS/Helper", scope: .userAgents, status: .targetFound)
        let background = BackgroundWorkspaceFixture.state(BackgroundInventorySnapshot(items: [configuration], unreadableSources: [], limited: false, checkedAt: Date()))
        let store = EbbStore(backgroundItemsState: background)
        store.section = .apps
        await background.load()
        let inventory = AppFileInventory(report: ApplicationInspectionReport(application: app, locations: [
            .init(path: app.path, role: "application", state: "measured", bytes: 100, alloc: 100)
        ], complete: true))
        var draft: Set<String> = [app.path]
        var openHelpers: () -> Void = {}
        let size = CGSize(width: 555, height: 500)
        func workspace(path: String) -> AnyView {
            AnyView(AppFileEvidenceWorkspace(inventory: inventory, isCurrent: true,
                helpers: .init(store: store, appPath: path, appName: app.name)) { covered, inspect, showHelpers in
                    let _ = openHelpers = showHelpers
                    AppFilesOutline(inventory: inventory, selection: Binding(get: { draft }, set: { draft = $0 }),
                                    reveal: { _ in }, covered: covered, inspect: inspect)
                }.buttonStyle(EbbButtonStyle()).frame(width: size.width, height: size.height))
        }
        let (host, window) = AppLibraryFixture.mount(workspace(path: app.path), size: size)
        defer { openHelpers = {}; window.contentView = nil }
        let outline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? AppFilesOutlineView }.first)
        let scroll = try XCTUnwrap(outline.enclosingScrollView)
        let coordinator = try XCTUnwrap(outline.dataSource as? AppFilesOutlineCoordinator)
        let frame = scroll.convert(scroll.bounds, to: host)
        openHelpers()
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(scroll.isHidden)
        XCTAssertFalse(coordinator.selectionEnabled)
        let labels = ["Background helpers", "App files", "1 configuration"]
        let rendered = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(rendered[label], label))) }
        XCTAssertEqual(store.section, .apps)
        XCTAssertNil(store.reviewPlan)

        host.rootView = workspace(path: "/Owned/Other.app")
        host.layoutSubtreeIfNeeded()
        let currentOutline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? AppFilesOutlineView }.first)
        let currentScroll = try XCTUnwrap(currentOutline.enclosingScrollView)
        let currentCoordinator = try XCTUnwrap(currentOutline.dataSource as? AppFilesOutlineCoordinator)
        XCTAssertFalse(currentScroll.isHidden)
        XCTAssertTrue(currentCoordinator.selectionEnabled)
        XCTAssertEqual(currentScroll.convert(currentScroll.bounds, to: host), frame)
        XCTAssertNil(try RenderedViewText.frames(in: host, labels: ["Background helpers"])["Background helpers"])
        XCTAssertEqual(draft, [app.path])
    }
}
