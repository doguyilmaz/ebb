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
        for kind in ["delete", "command", "unknown"] {
            let mixed = summary([trash, PlanItem(path: "/dummy/other", safety: "caution", action: FindingAction(kind: kind))])
            XCTAssertFalse(mixed.movesToTrash)
            XCTAssertTrue(mixed.recoveryNote.contains("cannot be undone"))
            XCTAssertEqual(mixed.actionTitle, "Remove selected files")
        }
        XCTAssertFalse(summary([manual, blocked]).movesToTrash)
        XCTAssertEqual(summary([]).runnableCount, 0)
    }
}
