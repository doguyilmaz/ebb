import AppKit
import Testing
@testable import EbbDesktop

@MainActor
struct NativeOperationHistoryTests {
    @Test func tenThousandReceiptsStayVirtualAndKeepTheirReadingAnchorAfterNewEntries() throws {
        let coordinator = OperationHistoryCoordinator(state: OperationHistoryState())
        let view = OperationHistoryContainer(coordinator: coordinator); view.frame = CGRect(x: 0, y: 0, width: 760, height: 400)
        let rows = (0..<10_000).map { OperationReceipt(operation: OperationHistoryFixture.operation("\($0)"), restored: false) }
        coordinator.update(rows: rows, context: "same"); view.layoutSubtreeIfNeeded()
        view.scroll.contentView.scroll(to: CGPoint(x: 0, y: 5000)); view.scroll.reflectScrolledClipView(view.scroll.contentView)
        view.table.selectRowIndexes(IndexSet(integer: 90), byExtendingSelection: false)
        let oldPosition = view.scroll.contentView.bounds.minY
        coordinator.update(rows: [OperationReceipt(operation: OperationHistoryFixture.operation("new"), restored: false)] + rows, context: "same")
        view.layoutSubtreeIfNeeded()
        #expect(view.table.numberOfRows == 10_001 && view.table.selectedRow == 91)
        #expect(view.scroll.contentView.bounds.minY == oldPosition+64)
        let cells = OperationHistoryFixture.views(view.table).compactMap { $0 as? OperationReceiptCell }
        #expect(!cells.isEmpty && cells.count < 25)
        print("OPERATION_HISTORY_SCALE rows=\(view.table.numberOfRows) cells=\(cells.count) oldY=\(oldPosition) retainedY=\(view.scroll.contentView.bounds.minY)")
        coordinator.detach()
    }
    @Test func retiredContextMenusCannotRevealOrCopyAChangedReceipt() throws {
        for transition in ["data", "context", "disabled", "detach"] {
            let coordinator = OperationHistoryCoordinator(state: OperationHistoryState()); let view = OperationHistoryContainer(coordinator: coordinator)
            var revealed: [String] = [], copied: [String] = []
            coordinator.reveal = { revealed.append($0) }; coordinator.copy = { copied.append($0) }
            let row = OperationReceipt(operation: OperationHistoryFixture.operation("a"), restored: false)
            coordinator.update(rows: [row], context: "first")
            let menu = try #require(coordinator.menu(row: 0)), token = try #require(coordinator.action(row: 0))
            if transition == "data" { coordinator.update(rows: [OperationReceipt(operation: row.operation, restored: true)], context: "first") }
            else if transition == "context" { coordinator.update(rows: [row], context: "second") }
            else if transition == "disabled" { coordinator.setInteractive(false); coordinator.setInteractive(true) }
            else { coordinator.detach() }
            #expect(coordinator.receipt(for: token) == nil)
            for item in menu.items { if let action = item.action { _ = NSApp.sendAction(action, to: item.target, from: item) } }
            #expect(revealed.isEmpty && copied.isEmpty)
            withExtendedLifetime(view) {}
        }
    }
    @Test func currentSelectionAndMenuUseTheRecordedTrashAndOriginalPaths() throws {
        let coordinator = OperationHistoryCoordinator(state: OperationHistoryState())
        let view = OperationHistoryContainer(coordinator: coordinator)
        var revealed: [String] = [], copied: [String] = []
        coordinator.reveal = { revealed.append($0) }; coordinator.copy = { copied.append($0) }
        let row = OperationReceipt(operation: OperationHistoryFixture.operation("a"), restored: false)
        coordinator.update(rows: [row], context: "first"); view.table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        #expect(coordinator.state.selectedID == "a")
        let menu = try #require(coordinator.menu(row: 0))
        for item in menu.items { if let action = item.action { _ = NSApp.sendAction(action, to: item.target, from: item) } }
        #expect(revealed == [row.operation.trashUrl!] && copied == [row.operation.path])
        coordinator.detach()
    }
    @Test func teardownDisconnectsAndReleasesCallbackOwners() {
        let coordinator = OperationHistoryCoordinator(state: OperationHistoryState()), view: OperationHistoryContainer
        view = OperationHistoryContainer(coordinator: coordinator)
        weak var released: NSObject?
        autoreleasepool { let owner = NSObject(); released = owner; coordinator.reveal = { [owner] _ in _ = owner }; coordinator.copy = { [owner] _ in _ = owner } }
        NativeOperationHistory.dismantleNSView(view, coordinator: coordinator)
        #expect(released == nil)
        #expect(view.table.delegate == nil && view.table.dataSource == nil && view.table.target == nil)
        #expect(view.table.keyHandler == nil && view.table.contextMenuProvider == nil && view.scroll.didScroll == nil)
    }
}
