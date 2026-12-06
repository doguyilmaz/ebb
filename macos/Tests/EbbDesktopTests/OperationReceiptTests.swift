import Testing
@testable import EbbDesktop

@MainActor
struct OperationReceiptTests {
    @Test func filtersAndRestoreEligibilityUseCompletedReceiptsAndMatchingUndoIDs() {
        let state = OperationHistoryState()
        state.operations = [OperationHistoryFixture.operation("undo-a", action: "undo"), OperationHistoryFixture.operation("a"), OperationHistoryFixture.operation("b"), OperationHistoryFixture.operation("old", identity: nil), OperationHistoryFixture.operation("failed", result: "failed"), OperationHistoryFixture.operation("undo-warning", action: "undo", logError: "unsaved")]
        state.filter = .restorable; #expect(state.listing.map(\.id) == ["b"])
        state.filter = .restored; #expect(state.listing.map(\.id) == ["undo-a", "a", "undo-warning"])
        state.filter = .attention; #expect(state.listing.map(\.id) == ["failed", "undo-warning"])
        state.filter = .all; state.query = "Archive-old"; #expect(state.listing.map(\.id) == ["old"])
    }
    @Test func failedUndoDoesNotMarkAnOriginalAsRestoredAndWarningsPreventAutomaticRestore() {
        let state = OperationHistoryState()
        state.operations = [OperationHistoryFixture.operation("undo-a", action: "undo", result: "failed"), OperationHistoryFixture.operation("a"), OperationHistoryFixture.operation("warning", logError: "unsaved")]
        #expect(state.listing.first { $0.id == "a" }?.canRestore == true)
        #expect(state.listing.first { $0.id == "warning" }?.canRestore == false)
        #expect(state.listing.first { $0.id == "warning" }?.needsAttention == true)
    }
    @Test func personalLocationsAndLegacyFinderActionRemainAvailable() throws {
        let receipt = OperationReceipt(operation: OperationHistoryFixture.operation("old", identity: nil), restored: false)
        #expect(receipt.name == "Archive-old.data" && receipt.location == "/SampleDisk/Projects")
        #expect(receipt.trashLocation != nil && !receipt.canRestore)
        let restored = OperationReceipt(operation: receipt.operation, restored: true)
        #expect(restored.statusTitle == "Restored" && restored.trashLocation == nil && !restored.canRestore)
    }
}
