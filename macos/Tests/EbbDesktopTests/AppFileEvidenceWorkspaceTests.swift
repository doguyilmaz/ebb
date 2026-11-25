import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppFileEvidenceWorkspaceTests: XCTestCase {
    func testRetiringTheEvidenceRestoresTheSameOutlineAndDraft() throws {
        let app = ApplicationMetadata(name: "Harbor Studio", bundleId: "org.fixture.Harbor", path: "/Owned/Applications/Harbor Studio.app")
        let path = "/Owned/Library/Containers/12345678-ABCD-1234-ABCD-123456789ABC"
        let rows = [ApplicationInspectionLocation(path: app.path, role: "application", state: "measured", bytes: 100, alloc: 100),
                    ApplicationInspectionLocation(path: path, relation: "container-metadata", role: "data", state: "measured", bytes: 30, alloc: 30)] +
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
            AnyView(AppFileEvidenceWorkspace(inventory: inventory, isCurrent: isCurrent) { covered, inspect in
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
        let labels = ["App files", "File details", "Copy location", "Container identity match", "Available for review"]
        let painted = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(painted[label], label))) }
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
}
