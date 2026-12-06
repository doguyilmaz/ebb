import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DeletionRemainderLayoutTests: XCTestCase {
    func testCleanupResultAndHistoryExposeTheRemainderInBothAppearances() throws {
        let path = "/SampleDisk/.ebb-delete-123456789abc"
        let operation = EbbCore.Operation(id: "review-0", planId: "review", path: "/SampleDisk/cache",
            action: "delete", time: "2026-11-26T12:00:00Z", bytes: 32, result: "failed",
            error: "Cleanup was interrupted.", retainedPath: path)
        let decoded = try JSONDecoder().decode(EbbCore.Operation.self, from: JSONEncoder().encode(operation))
        XCTAssertEqual(decoded.retainedPath, path)
        let receipt = OperationReceipt(operation: decoded, restored: false)
        XCTAssertFalse(receipt.canRestore)
        for (appearance, scheme) in [(NSAppearance.Name.aqua, ColorScheme.light), (.darkAqua, .dark)] {
            let result = PlanResultRow(operation: decoded, reveal: { _ in })
                .padding(20).font(EbbTheme.body).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle())
                .background(EbbTheme.paper).environment(\.colorScheme, scheme)
            let (resultHost, resultWindow) = AppLibraryFixture.mount(result, size: CGSize(width: 620, height: 230), appearance: NSAppearance(named: appearance))
            defer { resultWindow.contentView = nil }
            let action = "Show remainder in Finder"
            let resultLabels = [action, "123456789abc", "Cleanup was interrupted."]
            let resultFrames = try RenderedViewText.frames(in: resultHost, labels: resultLabels)
            for label in resultLabels { XCTAssertNotNil(resultFrames[label], label) }

            let inspector = OperationReceiptInspector(store: EbbStore(), receipt: receipt)
                .font(EbbTheme.body).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle())
                .background(EbbTheme.paper).environment(\.colorScheme, scheme)
            let (historyHost, historyWindow) = AppLibraryFixture.mount(inspector, size: CGSize(width: 336, height: 590), appearance: NSAppearance(named: appearance))
            defer { historyWindow.contentView = nil }
            let historyLabels = ["Original location", "Recorded remainder location", "123456789abc", action, "Reviewed size"]
            let historyFrames = try RenderedViewText.frames(in: historyHost, labels: historyLabels)
            for label in historyLabels { XCTAssertNotNil(historyFrames[label], label) }
            XCTAssertNil(try RenderedViewText.frames(in: historyHost, labels: ["Put back"])["Put back"])
        }
    }
}
