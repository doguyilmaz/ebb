import AppKit
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class SystemActivityProcessPresentationTests: XCTestCase {
    func testSameRowsStillSwitchTheNativeRankingAndCopyActions() throws {
        var reducer = SystemActivityReducer()
        let counters = (1...24).map {
            SystemActivityProcessCounter(id: .init(pid: Int32($0), startSeconds: 1), name: "Owned process \($0)",
                                         cpuNanoseconds: 0, sampledAt: 2, residentBytes: UInt64($0) * 1024)
        }
        let snapshot = reducer.append(.init(uptime: 2, logicalCPUs: 8, cpu: nil, memory: nil,
                                            disks: nil, network: nil, processes: counters))
        XCTAssertEqual(snapshot.topCPU, snapshot.topMemory)
        let state = SystemActivityPresentationState()
        let panel = SystemActivityPanel(snapshot: snapshot, history: .init(), phase: .paused, paused: true,
                                        togglePause: {}, retry: {}, presentation: state)
        let (host, window) = AppLibraryFixture.mount(panel, size: CGSize(width: 1112, height: 704))
        defer { window.contentView = nil }
        let table = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? SystemActivityProcessTableView }.first)
        XCTAssertEqual(table.accessibilityLabel(), "Processes · CPU rates unavailable")
        state.processes.rank = .memory
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(table.accessibilityLabel(), "Top Memory processes")
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        let coordinator = try XCTUnwrap(table.delegate as? SystemActivityProcessCoordinator)
        XCTAssertEqual(coordinator.action(kind: .pids)?.ids, [counters.last!.id])
    }

    func testTheActualPanelRetainsMemoryRankingSelectionAndViewportAcrossChartExpansion() throws {
        let presentation = SystemActivityPresentationState(); presentation.processes.rank = .memory
        let panel = SystemActivityPanel(snapshot: SystemActivityProcessFixture.snapshot(), history: .init(), phase: .live, paused: false, togglePause: {}, retry: {}, presentation: presentation)
        let host = NSHostingView(rootView: panel.frame(width: 1112, height: 704))
        let window = SystemActivityProcessFixture.mount(host, size: CGSize(width: 1112, height: 704))
        defer { window.contentView = nil }
        let first = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? SystemActivityProcessContainer }.first)
        first.table.selectRowIndexes(IndexSet(integer: 2), byExtendingSelection: false)
        first.scroll.contentView.scroll(to: CGPoint(x: 0, y: 320)); first.scroll.reflectScrolledClipView(first.scroll.contentView)
        let firstCoordinator = try XCTUnwrap(first.table.delegate as? SystemActivityProcessCoordinator)
        let action = try XCTUnwrap(firstCoordinator.action(kind: .pids))
        XCTAssertEqual(action.ids, Set([SystemActivityProcessID(pid: 22, startSeconds: 1)]))
        presentation.expanded = .memory; host.layoutSubtreeIfNeeded()
        XCTAssertFalse(SourcesFixture.views(host).contains { $0 is SystemActivityProcessContainer })
        presentation.expanded = nil; host.layoutSubtreeIfNeeded()
        let returned = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? SystemActivityProcessContainer }.first)
        returned.layoutSubtreeIfNeeded()
        XCTAssertFalse(first === returned)
        XCTAssertEqual(presentation.processes.rank, .memory)
        XCTAssertEqual(returned.table.accessibilityLabel(), "Top Memory processes")
        XCTAssertEqual(returned.table.selectedRowIndexes, IndexSet(integer: 2))
        XCTAssertEqual(returned.scroll.contentView.bounds.minY, 320)
        let coordinator = try XCTUnwrap(returned.table.delegate as? SystemActivityProcessCoordinator)
        XCTAssertEqual(coordinator.action(kind: .pids)?.ids, action.ids)
        XCTAssertTrue(firstCoordinator.isDetached)
    }

    func testNativeColumnsFitLargeValuesAndLongNamesAndBothRankingsRender() throws {
        var history = SystemActivityHistory()
        for index in 1...60 { history.append(.init(SystemActivityFixture.snapshot(Double(index) * 2))) }
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for rank in SystemActivityProcessRank.allCases {
                for width in [900.0, 1112.0] {
                    let state = SystemActivityPresentationState(); state.processes.rank = rank
                    let panel = SystemActivityPanel(snapshot: SystemActivityProcessFixture.snapshot(longName: true), history: history, phase: .live, paused: false, togglePause: {}, retry: {}, presentation: state)
                    let host = NSHostingView(rootView: panel.frame(width: width, height: 704).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                    let window = SystemActivityProcessFixture.mount(host, size: CGSize(width: width, height: 704)); window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                    defer { window.contentView = nil }
                    let table = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? SystemActivityProcessTableView }.first)
                    table.selectRowIndexes(IndexSet([0, 2]), byExtendingSelection: false); host.layoutSubtreeIfNeeded()
                    XCTAssertEqual(table.numberOfRows, 20); XCTAssertEqual(table.rowHeight, 38)
                    XCTAssertGreaterThanOrEqual(try XCTUnwrap(table.enclosingScrollView).contentView.bounds.height, 228)
                    try render(host, name: "system-processes-\(rank.rawValue)-\(Int(width))-\(appearance)")
                }
            }
            let state = SystemActivityProcessState()
            let name = String(repeating: "Archive 東京 Müşteri ", count: 30)
            let process = SystemActivityProcess(id: .init(pid: .max, startSeconds: 1), name: name, cpuPercent: 25_600, residentBytes: .max)
            let host = NSHostingView(rootView: SystemActivityProcessTable(rows: [process], state: state).frame(width: 852, height: 270).environment(\.colorScheme, scheme).background(EbbTheme.paper))
            let window = SystemActivityProcessFixture.mount(host); window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
            defer { window.contentView = nil }
            let view = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? SystemActivityProcessContainer }.first)
            view.layoutSubtreeIfNeeded()
            let pid = try XCTUnwrap(view.table.view(atColumn: 1, row: 0, makeIfNecessary: true) as? NativeFileValueCell)
            pid.layoutSubtreeIfNeeded()
            XCTAssertEqual(pid.value.stringValue, String(Int32.max)); XCTAssertLessThanOrEqual(pid.value.intrinsicContentSize.width, pid.value.bounds.width + 1)
            let named = try XCTUnwrap(view.table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? NativeFileValueCell)
            XCTAssertEqual(named.toolTip, name); XCTAssertEqual(named.value.lineBreakMode, .byTruncatingMiddle)
            try render(host, name: "system-processes-extreme-\(appearance)")
            let words = try RenderedViewText.frames(in: host, labels: [String(Int32.max)])
            XCTAssertNotNil(words[String(Int32.max)], "The complete numeric identity must also fit in the rendered cell")
        }
    }
    private func render(_ view: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_PROCESS_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds)); view.cacheDisplay(in: view.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
