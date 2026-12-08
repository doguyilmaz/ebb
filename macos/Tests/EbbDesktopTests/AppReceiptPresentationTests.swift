import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppReceiptPresentationTests: XCTestCase {
    private let path = "/SampleDisk/Library/Containers/01234567-89AB-CDEF-0123-456789ABCDEF"
    private let context = AppReviewContext(name: "Harbor Studio", role: "data", relation: "container-metadata", identifier: "org.fixture.Harbor")

    func testLegacyAndFutureReceiptsDoNotInferAppRelationshipsOrGrantRestore() throws {
        let json = #"{"id":"old","planId":"review","path":"/Library/Containers/01234567-89AB-CDEF-0123-456789ABCDEF","action":"trash","time":"2026-11-17T00:00:00Z","bytes":0,"result":"done"}"#
        let old = try JSONDecoder().decode(EbbCore.Operation.self, from: Data(json.utf8))
        let receipt = OperationReceipt(operation: old, restored: false)
        XCTAssertNil(old.appContext)
        XCTAssertNil(old.trashOutcome)
        XCTAssertNil(receipt.appSummary)
        XCTAssertEqual(receipt.name, "01234567-89AB-CDEF-0123-456789ABCDEF")
        XCTAssertFalse(receipt.canRestore)
        let future = RecordedAppFilePresentation(path: path, context: .init(name: "Harbor", role: "data", relation: "future"))
        XCTAssertEqual(future.title, receipt.name)
        XCTAssertNil(future.relationship)
        let wrongRole = RecordedAppFilePresentation(path: path, context: .init(name: "Harbor", role: "application", relation: "container-metadata"))
        XCTAssertEqual(wrongRole.title, receipt.name)
        XCTAssertNil(wrongRole.relationship)
    }

    func testTrashResultsRenderRecordedOutcomesAndHistoryCoverage() throws {
        let entries: [TrashOutcomeEntry] = [
            .init(name: "Draft.txt", state: "removed"),
            .init(name: "Personal archive", folder: true, state: "kept", reason: "Contains a protected document"),
            .init(name: "Old reference", folder: true, state: "incomplete", removedWithin: 1),
            .init(name: "Last item", state: "unprocessed")
        ]
        let outcome = TrashOutcome(removed: 5, kept: 1, incomplete: 1, unprocessed: 1, entries: entries)
        let operation = EbbCore.Operation(id: "empty", planId: "review", path: "/Volumes/Studio/.Trashes/501",
            action: "empty-trash", time: "", bytes: 4096, result: "failed", trashOutcome: outcome)
        XCTAssertEqual(try JSONDecoder().decode(EbbCore.Operation.self, from: JSONEncoder().encode(operation)), operation)
        XCTAssertEqual(OperationReceipt(operation: operation, restored: false).name, "Trash on Studio")
        XCTAssertEqual(OperationReceipt(operation: operation, restored: false).statusTitle, "Partially emptied")
        let result = PlanResult(planId: "review", failed: 1, ops: [operation])
        XCTAssertEqual(PlanReviewTally.completed(result).map(\.title), ["Partial"])
        XCTAssertFalse(OperationReceipt(operation: operation, restored: false).canRestore)
        for scheme in [ColorScheme.light, .dark] {
            let view = TrashResultDetails(operation: operation, outcome: outcome, onClose: {})
                .environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 620, height: 460),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let labels = ["Trash results", "History shows 4 of 8 items", "Permanently deleted", "Draft.txt",
                          "Personal archive", "Contains a protected document", "Old reference",
                          "1 entry removed inside this folder", "Last item"]
            let rendered = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(rendered[label], label) }
            if let path = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let file = scheme == .dark ? "trash-results-dark.png" : "trash-results-light.png"
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                    .write(to: URL(fileURLWithPath: path).appendingPathComponent(file))
            }
        }
    }

    func testRecordedReceiptRoundTripsAndIsSearchableWithoutChangingRecovery() throws {
        let operation = operation(context)
        let decoded = try JSONDecoder().decode(EbbCore.Operation.self, from: JSONEncoder().encode(operation))
        XCTAssertEqual(decoded, operation)
        let receipt = OperationReceipt(operation: decoded, restored: false)
        XCTAssertEqual(receipt.name, "App container · 01234567…CDEF")
        XCTAssertEqual(receipt.appSummary, "Harbor Studio · Documents and settings")
        XCTAssertTrue(receipt.canRestore)
        let state = OperationHistoryState()
        state.operations = [operation]
        for query in ["Harbor", "Documents", "01234567", "SampleDisk", "App container"] {
            state.query = query
            XCTAssertEqual(state.listing.map(\.id), [operation.id])
        }
        let cell = OperationReceiptCell(frame: .init(x: 0, y: 0, width: 500, height: 64))
        cell.configure(receipt); cell.layoutSubtreeIfNeeded()
        XCTAssertEqual(cell.location.stringValue, receipt.appSummary)
        XCTAssertEqual(cell.toolTip, path)
        XCTAssertTrue(cell.accessibilityLabel()?.contains(path) == true)
        let restored = OperationReceipt(operation: decoded, restored: true)
        XCTAssertEqual(restored.appSummary, receipt.appSummary)
        XCTAssertFalse(restored.canRestore)
    }

    func testBrowserSummaryAndReusedCellRetainExactPath() {
        let browser = AppReviewContext(name: "Harbor Studio", role: "data", relation: "native-host", browser: "Google Chrome", program: "/Applications/Harbor.app/Contents/MacOS/Host")
        let receipt = OperationReceipt(operation: operation(browser, path: "/SampleDisk/Library/NativeMessagingHosts/connection.json"), restored: false)
        XCTAssertEqual(receipt.name, "connection.json")
        XCTAssertEqual(receipt.appSummary, "Harbor Studio · Google Chrome connection")
        let cell = OperationReceiptCell(frame: .init(x: 0, y: 0, width: 500, height: 64))
        cell.configure(receipt)
        let old = OperationReceipt(operation: operation(nil), restored: false)
        cell.configure(old)
        XCTAssertEqual(cell.location.stringValue, old.location)
        XCTAssertFalse(cell.accessibilityLabel()?.contains("Harbor") == true)
    }

    func testReceiptAndResultLayoutsRemainBoundedWithLongAppNames() throws {
        for scheme in [ColorScheme.light, .dark] {
            for long in [false, true] {
                let context = long ? AppReviewContext(name: String(repeating: "Harbor 東京 workspace ", count: 24), role: "data", relation: "container-metadata", identifier: "org.fixture.Harbor") : context
                let receipt = OperationReceipt(operation: operation(context), restored: false)
                let store = OperationHistoryFixture.store("normal"); store.operations = [receipt.operation]; store.operationHistory.selectedID = receipt.id
                let root = ActivityView(store: store).frame(width: 1112, height: 704).environment(\.colorScheme, scheme).background(EbbTheme.paper)
                let host = NSHostingView(rootView: root)
                host.frame = .init(x: 0, y: 0, width: 1112, height: 704)
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }
                host.layoutSubtreeIfNeeded()
                let native = try XCTUnwrap(OperationHistoryFixture.views(host).compactMap { $0 as? OperationHistoryContainer }.first)
                XCTAssertEqual(native.table.numberOfRows, 1)
                let cell = try XCTUnwrap(native.table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? OperationReceiptCell)
                cell.layoutSubtreeIfNeeded()
                XCTAssertTrue(cell.bounds.contains(cell.name.frame))
                XCTAssertTrue(cell.bounds.contains(cell.location.frame))
                XCTAssertFalse(cell.name.frame.intersects(cell.location.frame))
                let result = NSHostingView(rootView: PlanResultRow(operation: receipt.operation, reveal: { _ in }, openReceipt: {})
                    .frame(width: 772).environment(\.colorScheme, scheme))
                XCTAssertLessThanOrEqual(result.fittingSize.height, 160)
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-receipt-\(long ? "long" : "normal")-\(scheme == .dark ? "dark" : "light").png"))
                }
            }
        }
    }

    private func operation(_ context: AppReviewContext?, path: String? = nil) -> EbbCore.Operation {
        .init(id: "fixture", planId: "review", path: path ?? self.path, action: "trash", time: "2026-11-17T00:00:00Z", bytes: 8192, result: "done", trashUrl: "/SampleDisk/.Trash/fixture", trashIdentity: "fixture", appContext: context)
    }
}
