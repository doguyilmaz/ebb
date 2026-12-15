import EbbCore
import XCTest
@testable import EbbDesktop

final class PlanActionSummaryTests: XCTestCase {
    func testMixedReviewTalliesSeparateKeptItemsAndEachActionType() {
        func item(_ kind: String, blocked: String? = nil) -> PlanItem {
            PlanItem(path: "/owned/" + kind, safety: "caution", action: .init(kind: kind), blocked: blocked)
        }
        let plan = Plan(id: "fixture", created: "", expires: "", source: "ui", items: [
            item("trash"), item("delete"), item("empty-trash"), item("delete", blocked: "Protected"),
            item("command"), item("manual"), item("new-kind")
        ])
        let summary = PlanActionSummary(plan: plan)
        XCTAssertEqual(summary.runnableCount, 5)
        XCTAssertEqual(summary.tallies, [
            .init(title: "Permanent deletion", count: 2, tone: .caution, action: .permanent),
            .init(title: "Cleanup tools", count: 1, tone: .caution, action: .tool),
            .init(title: "Other actions", count: 1, tone: .caution, action: .other),
            .init(title: "To Trash", count: 1, action: .trash),
            .init(title: "Kept", count: 2, tone: .kept, action: .kept)
        ])
        XCTAssertEqual(summary.itemIndices, [.trash: [0], .permanent: [1, 2], .tool: [4], .other: [6], .kept: [3, 5]])
    }

    func testEstimatedSizesFollowTheVisibleGroupAndExcludeKeptAndToolItems() throws {
        let items = [
            PlanItem(path: "/North/Preview.bin", bytes: 1024, safety: "caution", action: .init(kind: "trash")),
            PlanItem(path: "/South/Preview.bin", bytes: 2048, safety: "caution", action: .init(kind: "trash")),
            PlanItem(path: "/North/Cache", bytes: 0, safety: "regenerable", action: .init(kind: "delete")),
            PlanItem(path: "/South/.Trash", bytes: 4096, safety: "caution", action: .init(kind: "empty-trash")),
            PlanItem(path: "/North/Protected", bytes: 8192, safety: "caution", action: .init(kind: "delete"), blocked: "Protected"),
            PlanItem(path: "/North/Tool", bytes: 16384, safety: "caution", action: .init(kind: "command")),
        ]
        let plan = Plan(id: "fixture", created: "", expires: "", source: "ui", items: items)
        let summary = PlanActionSummary(plan: plan)
        XCTAssertEqual(summary.groupSizes[.trash], 3072)
        XCTAssertEqual(summary.groupSizes[.permanent], 4096)
        XCTAssertNil(summary.groupSizes[.tool])
        XCTAssertNil(summary.groupSizes[.kept])

        let north = try XCTUnwrap(PlanReviewFilter(query: "/North/", items: items))
        XCTAssertEqual(north.groupSizes[.trash], 1024)
        XCTAssertEqual(north.groupSizes[.permanent], 0)
        XCTAssertNil(north.groupSizes[.kept])
        XCTAssertNil(north.groupSizes[.tool])
        XCTAssertTrue(summary.actionsOutsideSearch(north)?.blocksConfirmation == true)
    }

    func testResultCountsTrashOnlyWithACompletedTrashOperation() {
        let result = PlanResult(planId: "fixture", freed: 60, done: 2, refused: 1, failed: 1, manual: 1, unprocessed: 1, ops: [
            Operation(id: "trash", planId: "fixture", path: "/owned/installer.dmg", action: "trash", time: "", bytes: 50, result: "done"),
            Operation(id: "refused", planId: "fixture", path: "/owned/changed.dmg", action: "trash", time: "", bytes: 100, result: "refused"),
            Operation(id: "delete", planId: "fixture", path: "/owned/cache", action: "delete", time: "", bytes: 10, result: "done")
        ])
        XCTAssertEqual(PlanReviewTally.completed(result), [
            .init(title: "In Trash", count: 1, outcome: .trashed),
            .init(title: "Deleted", count: 1, outcome: .completed),
            .init(title: "Kept", count: 2, tone: .kept, outcome: .kept),
            .init(title: "Failed", count: 1, tone: .caution, outcome: .failed),
            .init(title: "Unprocessed", count: 1, tone: .caution, outcome: .unprocessed)
        ])
        XCTAssertEqual(PlanReviewTally.completed(.init(planId: "legacy", done: 1)),
                       [.init(title: "Deleted", count: 1, outcome: .completed)])
        XCTAssertTrue(PlanReviewTally.completed(.init(planId: "empty")).isEmpty)
    }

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
        XCTAssertEqual(recoverable.recoveryNote, "Files in Trash still use disk space. Check Removed files for restore options.")
        for (kind, consequence) in [
            ("delete", "1 item will be permanently deleted."),
            ("empty-trash", "Reviewed Trash items are permanently deleted first."),
            ("command", "Cleanup tools cannot be undone."),
            ("unknown", "Other actions cannot be undone.")
        ] {
            let mixed = summary([trash, PlanItem(path: "/dummy/other", safety: "caution", action: FindingAction(kind: kind))])
            XCTAssertFalse(mixed.movesToTrash)
            XCTAssertTrue(mixed.needsCaution)
            XCTAssertNil(mixed.recoveryNote)
            XCTAssertEqual(Set(mixed.mixedRecoveryEffects.map(\.message)),
                           Set([consequence, "1 to Trash · Uses space · Restore in Removed files"]))
            XCTAssertEqual(mixed.actionTitle, kind == "delete" ? "Delete 1 and move 1 to Trash" : "Clean up 2 items")
        }
        let kept = summary([manual, blocked])
        XCTAssertFalse(kept.movesToTrash)
        XCTAssertFalse(kept.needsCaution)
        XCTAssertEqual(kept.actionTitle, "No actions to run")
        XCTAssertEqual(summary([]).runnableCount, 0)
        let deleted = PlanItem(path: "/dummy/previews", safety: "regenerable", action: FindingAction(kind: "delete"))
        let mixedWithKept = summary([trash, deleted, deleted, blocked, manual])
        XCTAssertEqual(mixedWithKept.mixedRecoveryEffects.first?.message, "2 items will be permanently deleted.")
        XCTAssertEqual(mixedWithKept.acknowledgement, "I understand that permanent deletion cannot be undone.")
        let unknown = summary([PlanItem(path: "/dummy/other", safety: "caution", action: .init(kind: "unknown"))])
        XCTAssertEqual(unknown.recoveryNote, "These actions cannot be undone.")
        XCTAssertEqual(unknown.actionTitle, "Clean up 1 item")
    }

    func testMixedTrashEffectsCountReviewedContentsAndNewMovesSeparately() {
        let move = PlanItem(path: "/Volumes/Studio/New", safety: "caution", action: .init(kind: "trash"))
        let contents = PlanItem(path: "/Volumes/Studio/.Trashes/501", safety: "caution", action: .init(kind: "empty-trash"),
                                trashContents: [.init(name: "Old"), .init(name: "Protected", keptReason: "Protected")])
        let blocked = PlanItem(path: "/Volumes/Archive/.Trashes/501", safety: "caution", action: .init(kind: "empty-trash"),
                               blocked: "Read-only", trashContents: [.init(name: "Original")])
        let otherMove = PlanItem(path: "/Volumes/Studio/Other", safety: "caution", action: .init(kind: "trash"))
        let plan = Plan(id: "mixed", created: "", expires: "", source: "ui", items: [move, contents, blocked, otherMove])
        XCTAssertEqual(PlanActionSummary(plan: plan).mixedRecoveryEffects.map(\.message),
                       ["First delete 1 from Trash permanently. Keep 2.", "2 to Trash · Uses space · Restore in Removed files"])
    }

    func testCompletionDescribesWhatActuallyHappenedAndChecksRestoreReceipts() {
        func trash(result: String = "done", identity: String? = nil, logError: String? = nil) -> EbbCore.Operation {
            Operation(id: "trash", planId: "fixture", path: "/owned/file", action: "trash", time: "",
                      result: result, trashUrl: "/owned/.Trash/file", trashIdentity: identity, logError: logError)
        }
        let summary = PlanActionSummary.completionNote
        XCTAssertEqual(summary(.init(planId: "fixture", refused: 1, ops: [trash(result: "refused")])), "No changes were completed.")
        for operation in [trash(), trash(identity: "identity", logError: "History unavailable")] {
            let result = PlanResult(planId: "fixture", done: 1, ops: [operation])
            XCTAssertTrue(summary(result).contains("Finder"))
            XCTAssertFalse(PlanActionSummary.hasRestorableItems(in: result))
        }
        let deletion = Operation(id: "delete", planId: "fixture", path: "/owned/cache", action: "delete", time: "", result: "done")
        XCTAssertTrue(summary(.init(planId: "fixture", done: 1, ops: [deletion])).contains("cannot be undone"))
        let mixed = PlanResult(planId: "fixture", done: 2, ops: [deletion, trash(identity: "identity")])
        XCTAssertTrue(summary(mixed).contains("Removed files"))
        XCTAssertTrue(PlanActionSummary.hasRestorableItems(in: mixed))
        XCTAssertNil(PlanResultRow.recovery(for: mixed.ops[1]))
        XCTAssertEqual(PlanResultRow.recovery(for: mixed.ops[0]), "Cannot be undone")
        XCTAssertNil(PlanResultRow.recovery(for: trash(identity: "identity", logError: "History unavailable")))
        XCTAssertNil(PlanResultRow.recovery(for: trash(result: "refused")))
        let unknownTrash = Operation(id: "unknown", planId: "fixture", path: "/owned/file", action: "trash", time: "",
                                     result: "done", trashUrl: "relative/file", trashIdentity: "identity")
        XCTAssertEqual(PlanResultRow.recovery(for: unknownTrash), "Trash location unavailable")
        let unknownTrashResult = PlanResult(planId: "fixture", done: 1, ops: [unknownTrash])
        XCTAssertFalse(PlanActionSummary.hasRestorableItems(in: unknownTrashResult))
        XCTAssertTrue(summary(unknownTrashResult).contains("locations are unavailable"))
        let partial = Operation(id: "empty", planId: "fixture", path: "/owned/.Trash", action: "empty-trash", time: "",
                                result: "failed")
        XCTAssertTrue(summary(.init(planId: "fixture", failed: 1, ops: [partial])).contains("could not be fully emptied"))
    }

    func testEachIrreversibleActionStatesItsEffectAtTheConfirmation() {
        for (kind, title, warning) in [
            ("delete", "Permanently delete 1 item", "cannot be restored"),
            ("empty-trash", "Empty Trash", "permanently deletes"),
            ("command", "Run cleanup tools", "cannot be undone"),
        ] {
            let item = PlanItem(path: "/dummy/item", safety: "caution", action: .init(kind: kind))
            let plan = Plan(id: "fixture", created: "", expires: "", source: "ui", items: [item])
            let summary = PlanActionSummary(plan: plan)
            XCTAssertTrue(summary.needsCaution)
            XCTAssertEqual(summary.actionTitle, title)
            XCTAssertEqual(summary.recoveryNote?.contains(warning), true)
        }
    }

    @MainActor func testOutcomeHeadlineReportsTheMeasuredFreeSpaceChange() throws {
        func operation(_ action: String, bytes: UInt64) -> EbbCore.Operation {
            Operation(id: action, planId: "fixture", path: "/owned/" + action, action: action, time: "", bytes: bytes, result: "done")
        }
        func headline(_ operations: [EbbCore.Operation], gained: Int64?) -> String? {
            let space = gained.map { PlanResult.SpaceChange(freeBefore: 1_000_000_000, freeAfter: UInt64(1_000_000_000 + $0), gained: $0) }
            return PlanActionSummary.outcomeHeadline(for: PlanResult(planId: "fixture", done: operations.count, ops: operations, space: space))
        }
        let deletion = operation("delete", bytes: 57_000_000), tool = operation("command", bytes: 900_000_000)
        let deleted = "\(DiskFormat.bytes(UInt64(57_000_000))) deleted."

        XCTAssertEqual(headline([deletion], gained: nil), deleted)
        XCTAssertEqual(headline([deletion], gained: 55_000_000), deleted)
        XCTAssertEqual(headline([deletion], gained: 90_000_000), deleted)
        XCTAssertEqual(headline([deletion], gained: 20_000_000), deleted + " Free space grew by \(DiskFormat.bytes(Int64(20_000_000))).")
        XCTAssertEqual(headline([deletion], gained: -4096), deleted + " Free space has not grown yet. macOS can release it later.")
        XCTAssertNil(headline([tool], gained: nil))
        XCTAssertEqual(headline([tool], gained: 120_000_000), "Free space grew by \(DiskFormat.bytes(Int64(120_000_000))).")
        XCTAssertEqual(headline([tool], gained: 0), "Free space did not grow. The tool may have had nothing to remove.")

        let payload = Data(#"{"planId":"fixture","freed":57,"done":1,"refused":0,"failed":0,"manual":0,"ops":[],"space":{"freeBefore":10,"freeAfter":4,"gained":-6}}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(PlanResult.self, from: payload).space, .init(freeBefore: 10, freeAfter: 4, gained: -6))
        let older = Data(#"{"planId":"fixture","freed":57,"done":1,"refused":0,"failed":0,"manual":0,"ops":[]}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(PlanResult.self, from: older).space)
    }

    func testAnItemTheReviewListedAsKeptDoesNotNeedAttentionAfterwards() {
        func operation(_ name: String, _ result: String) -> EbbCore.Operation {
            Operation(id: name, planId: "fixture", path: "/owned/" + name, action: "delete", time: "", bytes: 10, result: result, error: result == "done" ? nil : "kept")
        }
        func item(_ name: String, blocked: String? = nil) -> PlanItem {
            PlanItem(path: "/owned/" + name, safety: "regenerable", action: .init(kind: "delete"), blocked: blocked)
        }
        let result = PlanResult(planId: "fixture", done: 1, refused: 2, ops: [operation("cache", "done"), operation("repo", "refused"), operation("changed", "refused")])
        let results = PlanReviewResults(result: result, items: [item("cache"), item("repo", blocked: "This folder holds a Git repository."), item("changed")])
        XCTAssertEqual(results.attentionIndices, [2])
    }
}
