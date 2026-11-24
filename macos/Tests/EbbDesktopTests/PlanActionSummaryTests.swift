import EbbCore
import XCTest
@testable import EbbDesktop

final class PlanActionSummaryTests: XCTestCase {
    func testTrashCopyNeverDescribesRunnablePermanentOrToolActionsAsRecoverable() {
        func summary(_ items: [PlanItem]) -> PlanActionSummary {
            PlanActionSummary(plan: Plan(id: "fixture", created: "", expires: "", source: "ui", items: items))
        }
        let trash = PlanItem(path: "/dummy/file", safety: "caution", action: FindingAction(kind: "trash"))
        let manual = PlanItem(path: "/dummy/shared", safety: "caution", action: FindingAction(kind: "manual"))
        let blocked = PlanItem(path: "/dummy/blocked", safety: "caution", action: FindingAction(kind: "delete"), blocked: "Kept")
        let recoverable = summary([trash, manual, blocked])
        XCTAssertEqual(recoverable.runnableCount, 1)
        XCTAssertTrue(recoverable.movesToTrash)
        XCTAssertEqual(recoverable.actionTitle, "Move 1 item to Trash")
        XCTAssertFalse(recoverable.recoveryNote.contains("Permanent deletion"))
        for kind in ["delete", "empty-trash", "command", "unknown"] {
            let mixed = summary([trash, PlanItem(path: "/dummy/other", safety: "caution", action: FindingAction(kind: kind))])
            XCTAssertFalse(mixed.movesToTrash)
            XCTAssertTrue(mixed.needsCaution)
            XCTAssertTrue(mixed.recoveryNote.contains("Other actions have no Undo"))
            XCTAssertEqual(mixed.actionTitle, "Run reviewed actions")
        }
        let kept = summary([manual, blocked])
        XCTAssertFalse(kept.movesToTrash)
        XCTAssertFalse(kept.needsCaution)
        XCTAssertEqual(kept.actionTitle, "No actions to run")
        XCTAssertEqual(summary([]).runnableCount, 0)
    }

    func testEachIrreversibleActionStatesItsEffectAtTheConfirmation() {
        for (kind, title, warning) in [
            ("delete", "Permanently delete 1 item", "cannot be restored"),
            ("empty-trash", "Empty Trash", "permanently deletes"),
            ("command", "Run cleanup tools", "cannot undo"),
        ] {
            let item = PlanItem(path: "/dummy/item", safety: "caution", action: .init(kind: kind))
            let plan = Plan(id: "fixture", created: "", expires: "", source: "ui", items: [item])
            let summary = PlanActionSummary(plan: plan)
            XCTAssertTrue(summary.needsCaution)
            XCTAssertEqual(summary.actionTitle, title)
            XCTAssertTrue(summary.recoveryNote.contains(warning))
        }
    }
}
