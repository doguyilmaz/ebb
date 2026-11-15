import AppKit
import EbbRuntime
import XCTest
@testable import EbbDesktop

@MainActor
final class NativeSystemActivityProcessTests: XCTestCase {
    func testAValueTickCannotOverrideANewerScroll() {
        let state = SystemActivityProcessState(), coordinator = SystemActivityProcessCoordinator(state: state)
        let view = SystemActivityProcessContainer(coordinator: coordinator), window = SystemActivityProcessFixture.mount(view)
        defer { coordinator.detach(); window.contentView = nil }
        coordinator.update(rows: SystemActivityProcessFixture.rows(), rank: .cpu); view.layoutSubtreeIfNeeded()
        view.scroll.contentView.scroll(to: CGPoint(x: 0, y: 320)); view.scroll.reflectScrolledClipView(view.scroll.contentView)
        coordinator.update(rows: SystemActivityProcessFixture.rows(tick: 1), rank: .cpu)
        // A newer clip-scroll arrives before AppKit's next layout pass.
        view.scroll.contentView.scroll(to: CGPoint(x: 0, y: 420)); view.scroll.reflectScrolledClipView(view.scroll.contentView)
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(view.scroll.contentView.bounds.minY, 420)
    }

    func testFieldUpdatesKeepSelectionAndReadingPositionWithoutReloadingTheTable() throws {
        let state = SystemActivityProcessState(), coordinator = SystemActivityProcessCoordinator(state: state), table = AppListReloadRecorder()
        let view = SystemActivityProcessContainer(coordinator: coordinator, table: table)
        let window = SystemActivityProcessFixture.mount(view)
        defer { coordinator.detach(); window.contentView = nil }
        coordinator.update(rows: SystemActivityProcessFixture.rows(), rank: .cpu); view.layoutSubtreeIfNeeded()
        table.selectRowIndexes(IndexSet(integer: 2), byExtendingSelection: false)
        view.scroll.contentView.scroll(to: CGPoint(x: 0, y: 320)); view.scroll.reflectScrolledClipView(view.scroll.contentView)
        let position = view.scroll.contentView.bounds.minY, reloads = table.reloads, start = ProcessInfo.processInfo.systemUptime
        for tick in 1...200 { coordinator.update(rows: SystemActivityProcessFixture.rows(tick: tick), rank: .cpu) }
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(table.reloads, reloads)
        XCTAssertEqual(table.selectedRowIndexes, IndexSet(integer: 2))
        XCTAssertEqual(view.scroll.contentView.bounds.minY, position)
        XCTAssertEqual(view.scroll.scrollerStyle, .overlay); XCTAssertEqual(view.scroll.verticalScroller?.controlSize, .small)
        let cells = SourcesFixture.views(table).compactMap { $0 as? NativeFileValueCell }
        XCTAssertFalse(cells.isEmpty); XCTAssertLessThan(cells.count, 80)
        XCTAssertFalse(SourcesFixture.views(table).contains { String(describing: type(of: $0)).contains("NSHostingView") })
        print("SYSTEM_PROCESS_UPDATES count=200 reloads=\(table.reloads - reloads) visibleCells=\(cells.count) milliseconds=\((ProcessInfo.processInfo.systemUptime - start) * 1000)")
    }

    func testReorderingPreservesTheTopIdentityAndPIDReuseRetiresSelectionAndActions() throws {
        let state = SystemActivityProcessState(), coordinator = SystemActivityProcessCoordinator(state: state)
        let view = SystemActivityProcessContainer(coordinator: coordinator), rows = SystemActivityProcessFixture.rows()
        let window = SystemActivityProcessFixture.mount(view)
        defer { coordinator.detach(); window.contentView = nil }
        coordinator.update(rows: rows, rank: .cpu); view.layoutSubtreeIfNeeded()
        view.table.selectRowIndexes(IndexSet(integer: 4), byExtendingSelection: false)
        view.scroll.contentView.scroll(to: CGPoint(x: 0, y: 320)); view.scroll.reflectScrolledClipView(view.scroll.contentView)
        let action = try XCTUnwrap(coordinator.action(kind: .pids))
        var copied: [String] = []; coordinator.copy = { copied.append($0) }
        var reversed = Array(rows.reversed())
        coordinator.update(rows: reversed, rank: .cpu); view.layoutSubtreeIfNeeded()
        XCTAssertEqual(view.scroll.contentView.bounds.minY, 11 * 38 + 16)
        XCTAssertEqual(view.table.selectedRowIndexes, IndexSet(integer: 15))
        coordinator.activate(action); XCTAssertEqual(copied, ["5"])
        let previous = reversed[15]
        reversed[15] = .init(id: .init(pid: previous.id.pid, startSeconds: previous.id.startSeconds, startMicroseconds: 1), name: "Reused PID", cpuPercent: 0, residentBytes: 1)
        coordinator.update(rows: reversed, rank: .cpu); view.layoutSubtreeIfNeeded()
        XCTAssertTrue(view.table.selectedRowIndexes.isEmpty)
        coordinator.activate(action); XCTAssertEqual(copied, ["5"])
        XCTAssertFalse(coordinator.canCopy)
    }

    func testRankingBookmarksAndLateNativeTeardownCannotOverwriteTheReplacement() throws {
        let state = SystemActivityProcessState(), old = SystemActivityProcessCoordinator(state: state)
        let first = SystemActivityProcessContainer(coordinator: old), rows = SystemActivityProcessFixture.rows()
        let firstWindow = SystemActivityProcessFixture.mount(first)
        defer { old.detach(); firstWindow.contentView = nil }
        old.update(rows: rows, rank: .cpu); first.layoutSubtreeIfNeeded()
        first.table.selectRowIndexes(IndexSet(integer: 6), byExtendingSelection: false)
        first.scroll.contentView.scroll(to: CGPoint(x: 0, y: 320)); first.scroll.reflectScrolledClipView(first.scroll.contentView)
        state.rank = .memory; old.update(rows: Array(rows.reversed()), rank: .memory); first.layoutSubtreeIfNeeded()
        XCTAssertTrue(first.table.selectedRowIndexes.isEmpty); XCTAssertEqual(first.scroll.contentView.bounds.minY, 0)
        first.table.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        first.scroll.contentView.scroll(to: CGPoint(x: 0, y: 152)); first.scroll.reflectScrolledClipView(first.scroll.contentView)
        state.rank = .cpu; old.update(rows: rows, rank: .cpu); first.layoutSubtreeIfNeeded()
        XCTAssertEqual(first.table.selectedRowIndexes, IndexSet(integer: 6)); XCTAssertEqual(first.scroll.contentView.bounds.minY, 320)
        let action = try XCTUnwrap(old.action(kind: .pids))
        var oldCopies = 0; old.copy = { _ in oldCopies += 1 }
        let current = SystemActivityProcessCoordinator(state: state), second = SystemActivityProcessContainer(coordinator: current)
        let secondWindow = SystemActivityProcessFixture.mount(second)
        defer { current.detach(); secondWindow.contentView = nil }
        current.update(rows: rows, rank: .cpu); second.layoutSubtreeIfNeeded()
        old.activate(action); old.didScroll(0); old.detach()
        current.update(rows: SystemActivityProcessFixture.rows(tick: 1), rank: .cpu); second.layoutSubtreeIfNeeded()
        XCTAssertEqual(oldCopies, 0); XCTAssertTrue(current.canCopy)
        XCTAssertEqual(second.table.selectedRowIndexes, IndexSet(integer: 6)); XCTAssertEqual(second.scroll.contentView.bounds.minY, 320)
        state.rank = .memory; current.update(rows: Array(rows.reversed()), rank: .memory); second.layoutSubtreeIfNeeded()
        XCTAssertEqual(second.table.selectedRowIndexes, IndexSet(integer: 1)); XCTAssertEqual(second.scroll.contentView.bounds.minY, 152)
    }

    func testNativeCopyAndContextMenusRespectTheSelectedRangeAndDetach() throws {
        let state = SystemActivityProcessState(), coordinator = SystemActivityProcessCoordinator(state: state)
        let view = SystemActivityProcessContainer(coordinator: coordinator), window = SystemActivityProcessFixture.mount(view)
        defer { coordinator.detach(); window.contentView = nil }
        coordinator.update(rows: SystemActivityProcessFixture.rows(), rank: .cpu); view.layoutSubtreeIfNeeded()
        let native = try XCTUnwrap(view.table as? SystemActivityProcessTableView)
        let copyItem = NSMenuItem(title: "Copy", action: #selector(SystemActivityProcessTableView.copy(_:)), keyEquivalent: "c")
        XCTAssertFalse(native.validateMenuItem(copyItem))
        var copies: [String] = []; coordinator.copy = { copies.append($0) }
        state.copyReadings(for: .cpu)
        XCTAssertEqual(copies.count, 1); XCTAssertEqual(copies[0].split(separator: "\n").count, 21)
        copies.removeAll()
        native.selectRowIndexes(IndexSet([1, 3]), byExtendingSelection: false)
        XCTAssertTrue(native.validateMenuItem(copyItem))
        let menu = try XCTUnwrap(coordinator.menu(row: 3)); XCTAssertEqual(menu.items.count, 3)
        let pids = try XCTUnwrap(menu.items.last?.representedObject as? SystemActivityProcessCopyAction)
        coordinator.activate(pids); XCTAssertEqual(copies, ["2\n4"])
        let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0, context: nil, characters: "c", charactersIgnoringModifiers: "c", isARepeat: false, keyCode: 8))
        native.keyDown(with: key)
        XCTAssertEqual(copies.count, 2); XCTAssertTrue(copies[1].hasPrefix("Process\tPID\tCPU\tMemory\n"))
        XCTAssertTrue(copies[1].contains("Worker 2\t2\t")); XCTAssertTrue(copies[1].contains("Worker 4\t4\t"))
        coordinator.setInteractive(false); coordinator.activate(pids); native.copy(nil)
        XCTAssertFalse(native.validateMenuItem(copyItem)); XCTAssertNil(coordinator.menu(row: 1)); XCTAssertEqual(copies.count, 2)
        coordinator.setInteractive(true); coordinator.activate(pids); XCTAssertEqual(copies.count, 2)
        weak var released: NSObject?
        autoreleasepool { let owner = NSObject(); released = owner; coordinator.copy = { [owner] _ in _ = owner } }
        coordinator.detach(); XCTAssertNil(released)
        XCTAssertNil(native.dataSource); XCTAssertNil(native.delegate); XCTAssertNil(native.processMenu); XCTAssertNil(native.copyReadings); XCTAssertNil(native.canCopyReadings)
        native.copy(nil); coordinator.activate(pids); XCTAssertTrue(coordinator.isDetached)
    }

    func testUnavailableCPURatesAndPendingRankCannotBecomeDifferentCopiedRows() throws {
        let state = SystemActivityProcessState(), coordinator = SystemActivityProcessCoordinator(state: state)
        let view = SystemActivityProcessContainer(coordinator: coordinator), window = SystemActivityProcessFixture.mount(view)
        defer { coordinator.detach(); window.contentView = nil }
        let rows = SystemActivityProcessFixture.rows().map { SystemActivityProcess(id: $0.id, name: $0.name, cpuPercent: nil, residentBytes: $0.residentBytes) }
        coordinator.update(rows: rows, rank: .cpu); view.layoutSubtreeIfNeeded()
        XCTAssertEqual(view.table.accessibilityLabel(), "Processes · CPU rates unavailable")
        view.table.selectRowIndexes(IndexSet(integer: 2), byExtendingSelection: false)
        let action = try XCTUnwrap(coordinator.action(kind: .readings))
        var copies: [String] = []; coordinator.copy = { copies.append($0) }
        coordinator.activate(action); XCTAssertTrue(try XCTUnwrap(copies.first).contains("\t—\t"))
        state.rank = .memory
        coordinator.activate(action); state.copyReadings(for: .memory)
        XCTAssertFalse(coordinator.canCopy); XCTAssertNil(coordinator.menu(row: 2)); XCTAssertEqual(copies.count, 1)
        coordinator.update(rows: Array(rows.reversed()), rank: .memory); view.layoutSubtreeIfNeeded()
        state.copyReadings(for: .memory); XCTAssertEqual(copies.count, 2)
    }
}
