import AppKit
import EbbCore
import Testing
@testable import EbbDesktop

@MainActor
struct NativeHistoryChangesTests {
    @Test func newQueryWithIdenticalRowsRetiresSelectionAndRootChangesRefreshLabels() throws {
        let coordinator = HistoryChangesCoordinator(state: HistoryState())
        let view = HistoryChangesContainer(coordinator: coordinator)
        defer { coordinator.detach() }
        view.frame = CGRect(x: 0, y: 0, width: 1000, height: 320)
        let rows = [Change(path: "/SampleDisk/Group/Projects/Work", before: 1, after: 2, delta: 1)]
        coordinator.update(rows: rows, key: "p", root: "/SampleDisk")
        view.layoutSubtreeIfNeeded()
        view.table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        let generation = coordinator.generation
        coordinator.update(rows: rows, key: "pr", root: "/SampleDisk")
        #expect(coordinator.generation != generation)
        #expect(view.table.selectedRow == -1)
        coordinator.update(rows: rows, key: "pr", root: "/SampleDisk/Group")
        view.layoutSubtreeIfNeeded()
        let cell = try #require(view.table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? HistoryChangeNameCell)
        #expect(cell.location.stringValue == "Projects")
    }

    @Test func tenThousandChangesRemainVirtualAndRetainPositionAcrossMetadataRefresh() throws {
        let state = HistoryState()
        let coordinator = HistoryChangesCoordinator(state: state)
        let view = HistoryChangesContainer(coordinator: coordinator)
        view.frame = CGRect(x: 0, y: 0, width: 1000, height: 320)
        let rows = (0..<10_000).map { Change(path: "/SampleDisk/Folder-\($0)", before: 20 << 20, after: 40 << 20, delta: 20 << 20) }
        coordinator.update(rows: rows, key: "pair", root: "/SampleDisk")
        view.layoutSubtreeIfNeeded()
        view.scroll.contentView.scroll(to: CGPoint(x: 0, y: 5000)); view.scroll.reflectScrolledClipView(view.scroll.contentView)
        view.table.selectRowIndexes(IndexSet(integer: 90), byExtendingSelection: false)
        let position = view.scroll.contentView.bounds.minY
        var changed = rows; changed[90] = Change(path: rows[90].path, before: 20 << 20, after: 50 << 20, delta: 30 << 20)
        coordinator.update(rows: changed, key: "pair", root: "/SampleDisk"); view.layoutSubtreeIfNeeded()
        #expect(view.table.numberOfRows == 10_000)
        #expect(view.table.selectedRow == 90)
        #expect(view.scroll.contentView.bounds.minY == position)
        let cells = AppLibraryFixture.views(view.table).compactMap { $0 as? HistoryChangeNameCell }
        #expect(!cells.isEmpty && cells.count < 25)
        print("HISTORY_CHANGE_SCALE rows=\(view.table.numberOfRows) cells=\(cells.count) retainedY=\(view.scroll.contentView.bounds.minY)")
        coordinator.detach()
    }

    @Test func retiredMenuAndKeyboardActionsCannotOpenOrCopyAnotherComparison() throws {
        for transition in ["data", "context", "disabled", "detach"] {
            let coordinator = HistoryChangesCoordinator(state: HistoryState())
            let view = HistoryChangesContainer(coordinator: coordinator)
            var opened: [String] = [], copied: [String] = []
            coordinator.open = { opened.append($0) }; coordinator.copy = { copied.append($0) }
            let row = Change(path: "/SampleDisk/Work", before: 1, after: 2, delta: 1)
            coordinator.update(rows: [row], key: "first", root: "/SampleDisk")
            let menu = try #require(coordinator.menu(row: 0))
            let token = try #require(coordinator.action(row: 0))
            if transition == "data" { coordinator.update(rows: [.init(path: row.path, before: 2, after: 4, delta: 2)], key: "first", root: "/SampleDisk") }
            else if transition == "context" { coordinator.update(rows: [row], key: "second", root: "/SampleDisk") }
            else if transition == "disabled" { coordinator.setInteractive(false); coordinator.setInteractive(true) }
            else { coordinator.detach() }
            coordinator.activate(token)
            for item in menu.items { if let action = item.action { _ = NSApp.sendAction(action, to: item.target, from: item) } }
            #expect(opened.isEmpty && copied.isEmpty)
            withExtendedLifetime(view) {}
        }
    }

    @Test func currentMenuAndReturnOpenTheRecordedFolderPath() throws {
        let coordinator = HistoryChangesCoordinator(state: HistoryState())
        let view = HistoryChangesContainer(coordinator: coordinator)
        var opened: [String] = [], copied: [String] = []
        coordinator.open = { opened.append($0) }; coordinator.copy = { copied.append($0) }
        let path = "/SampleDisk/Projects + 東京"
        coordinator.update(rows: [.init(path: path, before: 1, after: 2, delta: 1)], key: "pair", root: "/SampleDisk")
        view.table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 36))
        #expect(coordinator.handleKey(event))
        let menu = try #require(coordinator.menu(row: 0))
        for item in menu.items { if let action = item.action { _ = NSApp.sendAction(action, to: item.target, from: item) } }
        #expect(opened == [path, path] && copied == [path])
        coordinator.detach()
    }

    @Test func closingTheNativeTableReleasesCallbacksAndPreservesItsPagePosition() throws {
        let state = HistoryState(); state.changeContext = "pair"; state.changePosition = 100
        let coordinator = HistoryChangesCoordinator(state: state)
        let view = HistoryChangesContainer(coordinator: coordinator)
        weak var released: NSObject?
        autoreleasepool {
            let owner = NSObject(); released = owner
            coordinator.open = { [owner] _ in _ = owner }
            coordinator.copy = { [owner] _ in _ = owner }
        }
        NativeHistoryChanges.dismantleNSView(view, coordinator: coordinator)
        #expect(released == nil)
        #expect(view.table.delegate == nil && view.table.dataSource == nil && view.table.target == nil)
        #expect(view.table.keyHandler == nil && view.table.contextMenuProvider == nil && view.scroll.didScroll == nil)
        #expect(state.changePosition == 100)
        coordinator.update(rows: [.init(path: "/new", delta: 1)], key: "new", root: "/")
        #expect(coordinator.numberOfRows(in: view.table) == 0)
    }

    @Test func aDifferentCurrentSourceKeepsCopyButRefusesFolderNavigation() throws {
        let state = HistoryState()
        let coordinator = HistoryChangesCoordinator(state: state)
        let view = HistoryChangesContainer(coordinator: coordinator)
        let recorded = "/Volumes/Archive/Project"
        var opened: [String] = [], copied: [String] = []
        coordinator.open = { opened.append($0) }; coordinator.copy = { copied.append($0) }
        coordinator.update(rows: [.init(path: recorded, before: 2, after: 4, delta: 2)], key: "pair", root: "/Volumes/Archive")
        view.table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        #expect(state.focusedChange == .init(context: "pair", path: recorded))
        coordinator.canOpen = { _ in false }
        let menu = try #require(coordinator.menu(row: 0))
        #expect(menu.items.map(\.title) == ["Copy location"])
        coordinator.openSelected()
        let item = try #require(menu.items.first)
        let action = try #require(item.action)
        _ = NSApp.sendAction(action, to: item.target, from: item)
        #expect(opened.isEmpty)
        #expect(copied == [recorded])
        coordinator.detach()
    }
}
