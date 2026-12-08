import AppKit
import EbbCore
import Foundation
@testable import EbbDesktop

@MainActor
enum OperationHistoryFixture {
    static func operation(_ id: String, action: String = "trash", result: String = "done", long: Bool = false, identity: String? = "fixture", logError: String? = nil, planID: String = "review-123") -> EbbCore.Operation {
        let itemID = action == "undo" && id.hasPrefix("undo-") ? String(id.dropFirst(5)) : id
        return .init(id: id, planId: planID, path: "/SampleDisk/Projects/" + (long ? String(repeating: "Müşteri arşivi 東京 — ", count: 12) : "Archive-\(itemID)") + ".data", action: action, time: "2026-11-14T12:00:00Z", bytes: 671_088_640, result: result, error: result == "done" ? nil : long ? String(repeating: "The file changed while this operation was being reviewed. ", count: 35) : "The file changed after review.", trashUrl: action == "trash" ? "/SampleDisk/.Trash/Archive-\(itemID).data" : nil, trashIdentity: action == "trash" ? identity : nil, logError: logError)
    }
    static func store(_ variant: String) -> EbbStore {
        let store = EbbStore(); store.section = .activity
        if variant != "disconnected" { store.connection = .ready(try! EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "history-layout")) }
        if variant != "empty" && variant != "loading" {
            store.operations = [operation("undo-a", action: "undo"), operation("b", long: variant == "long"), operation("a"), operation("old", identity: nil), operation("failed", result: "failed", long: variant == "long"), operation("refused", result: "refused"), operation("deleted", action: "delete"), operation("tool", action: "command"), operation("undo-warning", action: "undo", logError: "Fixture receipt not saved")]
            store.operationHistory.selectedID = variant == "restored" ? "a" : variant == "legacy" ? "old" : variant == "failed" || variant == "long" ? "failed" : variant == "receipt" ? "undo-warning" : variant == "deleted" ? "deleted" : "b"
        }
        if variant == "loading" { store.loading = true }
        if variant == "busy" { store.busyAction = "Restoring files…" }
        if variant == "no-matches" { store.operationHistory.query = "No matching history" }
        return store
    }
    static func views(_ root: NSView) -> [NSView] { [root] + root.subviews.flatMap { views($0) } }
}
