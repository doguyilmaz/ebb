import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppPersonalHistoryLayoutTests: XCTestCase {
    private let app = ApplicationMetadata(name: "Harbor Studio", bundleId: "org.fixture.Harbor", version: "1.2.3", path: "/OwnedFixture/Applications/Harbor Studio.app")
    private let directory = "/OwnedFixture/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments"

    private var report: ApplicationInspectionReport {
        .init(application: app, locations: [.init(path: app.path, role: "application", state: "measured", bytes: 5242880, alloc: 5242880)] +
              ["sfl2", "sfl3", "sfl4"].map { .init(path: directory + "/org.fixture.Harbor." + $0, relation: "recent-documents", role: "data", state: "measured", bytes: 2048, alloc: 4096) }, complete: true)
    }

    func testHistoryRowsAndExplicitSelectionPreserveNativeWorkspaceGeometry() async throws {
        let store = EbbStore(), client = AppInspectionFixtureClient(report: report)
        store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: "history-layout"))
        store.section = .apps
        store.appsState.replaceCatalogue(.init(apps: [app], complete: true))
        store.appsState.selectApp(app.path)
        let settled = expectation(description: "History inspection ready")
        let observation = store.appInspection.$phase.sink { if $0.ready != nil { settled.fulfill() } }
        store.appInspection.inspect(app, client: client, paths: [])
        await fulfillment(of: [settled], timeout: 5); observation.cancel()
        let inventory = try XCTUnwrap(store.appInspection.phase.ready?.inventory)
        let activity = AppActivity(runningPaths: [])
        for width in [610.0, 781.0] {
            for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                store.appInspection.selected = inventory.initialSelection
                let (host, window) = AppLibraryFixture.mount(LiveInstalledAppDetail(store: store, activity: activity, app: app)
                    .background(EbbTheme.paper).environment(\.colorScheme, scheme), size: CGSize(width: width, height: 704))
                window.appearance = NSAppearance(named: name == "light" ? .aqua : .darkAqua)
                let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSOutlineView }.first)
                let scroll = try XCTUnwrap(table.enclosingScrollView)
                let frame = scroll.convert(scroll.bounds, to: host)
                XCTAssertEqual(table.numberOfRows, 5)
                XCTAssertLessThanOrEqual(table.bounds.height, scroll.contentSize.height, "Three history formats should fit this normal inspector")
                for row in 2..<5 {
                    let cell = try XCTUnwrap(table.view(atColumn: 0, row: row, makeIfNecessary: true) as? AppFileNameCell)
                    cell.layoutSubtreeIfNeeded()
                    XCTAssertTrue(cell.name.stringValue.hasPrefix("Recent documents"))
                    XCTAssertEqual(cell.check.state, .off)
                    XCTAssertLessThanOrEqual(try XCTUnwrap(cell.name.cell).cellSize.width, cell.name.bounds.width)
                    XCTAssertLessThanOrEqual(try XCTUnwrap(cell.detail.cell).cellSize.width, cell.detail.bounds.width)
                }
                try capture(host, "history-files-\(name)-\(Int(width))")
                let coordinator = try XCTUnwrap(table.dataSource as? AppFilesOutlineCoordinator)
                let selected = try XCTUnwrap(table.item(atRow: 3) as? AppFileNode)
                table.selectRowIndexes(IndexSet(integer: 3), byExtendingSelection: false)
                coordinator.toggleCurrent(); host.layoutSubtreeIfNeeded()
                XCTAssertEqual(store.appInspection.selected, [app.path, try XCTUnwrap(selected.path)])
                XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frame)
                XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === table })
                let footer = CGRect(x: 0, y: host.isFlipped ? 616 : 0, width: width, height: 88)
                XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["2 selected"], region: footer)["2 selected"])
                window.contentView = nil
            }
        }
        await store.stop()
    }

    func testHistoryEffectAndKeptReasonRemainReadableInBothAppearances() throws {
        let path = directory + "/org.fixture.Harbor.sfl3"
        let location = ApplicationInspectionLocation(path: path, relation: "recent-documents", shared: true, role: "data", state: "kept", reason: "Another installed copy may use this history.")
        let kept = ApplicationInspectionReport(application: app, locations: [location], complete: true)
        let item = PlanItem(path: path, bytes: 2048, safety: "caution", action: .init(kind: "trash"), appContext: .init(name: app.name, role: "data", relation: "recent-documents"))
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let (host, window) = AppLibraryFixture.mount(AppInspectionKeptFiles(report: kept).environment(\.colorScheme, scheme), size: CGSize(width: 704, height: 470))
            window.appearance = NSAppearance(named: name == "light" ? .aqua : .darkAqua)
            let labels = ["Recent documents", "Personal history", "Another installed copy", "Recent document history"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label))) }
            try capture(host, "history-kept-\(name)"); window.contentView = nil

            let details = NSHostingView(rootView: PlanItemDetails(item: item) {}
                .frame(width: 700, height: 330).environment(\.colorScheme, scheme))
            details.frame.size = details.fittingSize
            let detailWindow = NSWindow(contentRect: details.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            detailWindow.appearance = NSAppearance(named: name == "light" ? .aqua : .darkAqua)
            detailWindow.contentView = details; details.layoutSubtreeIfNeeded()
            XCTAssertEqual(details.bounds.width, 700, accuracy: 1)
            XCTAssertEqual(details.bounds.height, 330, accuracy: 1)
            try capture(details, "history-review-\(name)")
            let effectLabels = ["Effect", "documents stay", "in place", "Copy location"]
            let visible = try RenderedViewText.frames(in: details, labels: effectLabels)
            for label in effectLabels { XCTAssertTrue(details.bounds.contains(try XCTUnwrap(visible[label], label))) }
            detailWindow.contentView = nil
        }
    }

    private func capture(_ view: NSView, _ name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_HISTORY_RENDER_DIR"] else { return }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds)); view.cacheDisplay(in: view.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
