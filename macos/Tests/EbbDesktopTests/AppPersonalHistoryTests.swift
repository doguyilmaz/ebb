import AppKit
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class AppPersonalHistoryTests: XCTestCase {
    private let app = ApplicationMetadata(name: "Editor", bundleId: "org.example.Editor", path: "/Applications/Editor.app")
    private let history = "/Users/sample/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments/org.example.Editor.sfl3"

    func testNativeKeptCellUsesReadableHistoryLabelAndResetsOnReuse() throws {
        let cell = AppKeptFileCell(frame: CGRect(x: 0, y: 0, width: 270, height: 58))
        let location = ApplicationInspectionLocation(path: history, relation: "recent-documents", shared: true, role: "data", state: "kept")
        cell.configure(location); cell.layoutSubtreeIfNeeded()
        let title = try XCTUnwrap(cell.subviews.compactMap { $0 as? NSTextField }.first { $0.stringValue == "Recent documents · SFL3" })
        XCTAssertLessThanOrEqual(try XCTUnwrap(title.cell).cellSize.width, title.bounds.width)
        XCTAssertTrue(cell.accessibilityLabel()?.contains("Personal history") == true)
        XCTAssertTrue(cell.accessibilityLabel()?.contains(history) == true)
        let preference = ApplicationInspectionLocation(path: "/Users/sample/Library/Preferences/org.example.Editor.plist", relation: "identifier", shared: true, role: "data", state: "kept")
        cell.configure(preference); cell.layoutSubtreeIfNeeded()
        XCTAssertTrue(cell.accessibilityLabel()?.hasPrefix("org.example.Editor.plist, Preferences") == true)
        XCTAssertFalse(cell.accessibilityLabel()?.contains("Recent documents") == true)
    }

    func testHistoryIsSeparateAndExcludedFromDefaultsAndOrdinaryShortcuts() throws {
        for relation in ["recent-documents", "identifier"] {
            let location = ApplicationInspectionLocation(path: history, relation: relation, role: "data", state: "measured", bytes: 64, alloc: 4096)
            let report = ApplicationInspectionReport(application: app, locations: [
                .init(path: app.path, role: "application", state: "measured", bytes: 100, alloc: 100), location
            ], complete: true)
            let inventory = AppFileInventory(report: report)
            XCTAssertEqual(inventory.personalHistoryPaths, [history])
            XCTAssertEqual(inventory.initialSelection, [app.path])
            XCTAssertEqual(inventory.ordinarySelection, [app.path])
            XCTAssertTrue(inventory.resetPaths.isEmpty)
            XCTAssertTrue(inventory.cachePaths.isEmpty)
            XCTAssertTrue(inventory.removablePaths.contains(history), "Deliberate selection remains available")
            let group = try XCTUnwrap(inventory.roots.first { $0.title == "Personal history" })
            XCTAssertEqual(group.children.count, 1)
            XCTAssertEqual(group.children.first?.path, history)
        }
    }

    func testSharedHistoryRemainsKeptAndRecordedContextExplainsTheEffect() throws {
        let location = ApplicationInspectionLocation(path: history, relation: "recent-documents", shared: true, role: "data", state: "kept", reason: "Another installed app uses this history.")
        let inventory = AppFileInventory(report: ApplicationInspectionReport(application: app, locations: [location], complete: true))
        XCTAssertTrue(inventory.personalHistoryPaths.isEmpty)
        XCTAssertTrue(inventory.removablePaths.isEmpty)
        XCTAssertEqual(inventory.roots.first?.title, "Personal history")
        let report = ApplicationInspectionReport(application: app, locations: [location], complete: true)
        for query in ["Personal history", "Recent documents", "org.example.Editor.sfl3"] {
            let kept = AppKeptFilesPresentation(report: report, query: query)
            XCTAssertEqual(kept.visible.map(\.path), [history])
            XCTAssertEqual(kept.node(for: location).title, "Recent documents · SFL3")
        }
        let evidence = AppFileEvidence(location: location)
        XCTAssertEqual(evidence.title, "Recent document history")
        XCTAssertTrue(evidence.effect?.contains("not the documents themselves") == true)
        XCTAssertTrue(evidence.selectionNote?.contains("not a rebuildable cache") == true)
        let context = AppReviewContext(name: app.name, role: "data", relation: "recent-documents")
        let presentation = RecordedAppFilePresentation(path: history, context: context)
        XCTAssertEqual(presentation.title, "Recent documents · SFL3")
        XCTAssertEqual(presentation.relationship, "Personal history")
        XCTAssertEqual(presentation.summary, "Editor · Personal history")
        XCTAssertNil(RecordedAppFilePresentation(path: history, context: nil).relationship, "Legacy receipts must not infer relationships")
    }
}
