import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class OperationHistoryTransitionLayoutTests: XCTestCase {
    func testOpeningCleanupHistoryScrollsToTheInitialReceiptOnlyOnce() throws {
        let state = OperationHistoryState()
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "scoped-history-layout")
        let target = EbbCore.Operation(id: "remainder", planId: "new", path: "/SampleDisk/cache", action: "delete",
            time: "2026-11-26T12:00:00Z", bytes: 32, result: "failed", retainedPath: "/SampleDisk/.ebb-delete-aabbccddeeff")
        let coordinator = OperationHistoryCoordinator(state: state)
        let container = OperationHistoryContainer(coordinator: coordinator)
        container.frame = CGRect(x: 0, y: 0, width: 730, height: 370)
        let window = NSWindow(contentRect: container.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        defer { window.contentView = nil }
        window.contentView = container
        container.layoutSubtreeIfNeeded()
        XCTAssertTrue(state.showResult(PlanResult(planId: target.planId, ops: [target]), client: client))
        coordinator.update(rows: [], context: state.contextKey)
        state.operations = (0..<30).map { OperationHistoryFixture.operation("\($0)", action: "delete", planID: "new") } + [target]
        coordinator.update(rows: state.listing, context: state.contextKey)
        container.layoutSubtreeIfNeeded()
        let selected = container.table.selectedRow
        XCTAssertEqual(selected, 30)
        XCTAssertTrue(container.scroll.documentVisibleRect.intersects(container.table.rect(ofRow: selected)))
        let sizeCell = try XCTUnwrap(container.table.view(atColumn: 2, row: selected, makeIfNecessary: true) as? NativeFileValueCell)
        XCTAssertEqual(sizeCell.value.stringValue, "—")
        XCTAssertEqual(sizeCell.toolTip, "Reviewed size: \(DiskFormat.bytes(target.bytes))")
        let menu = try XCTUnwrap(coordinator.menu(row: selected))
        let action = try XCTUnwrap(menu.items.first { $0.title == "Show remainder in Finder" })
        var revealed: [String] = []
        coordinator.reveal = { revealed.append($0) }
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(action.action), to: action.target, from: action))
        XCTAssertEqual(revealed, [target.retainedPath])

        container.scroll.restore(to: 0)
        container.layoutSubtreeIfNeeded()
        coordinator.update(rows: state.listing, context: state.contextKey)
        XCTAssertEqual(container.scroll.documentVisibleRect.minY, 0, accuracy: 2)
        state.query = "archive-0"
        coordinator.update(rows: state.listing, context: state.contextKey)
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(action.action), to: action.target, from: action))
        XCTAssertEqual(revealed, [target.retainedPath])

        let first = try XCTUnwrap(state.operations.first)
        let result = PlanResult(planId: target.planId, ops: [first, target])
        XCTAssertTrue(state.showResult(result, selecting: target, client: client))
        let resultContext = state.contextKey
        coordinator.update(rows: state.listing, context: resultContext)
        container.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(container.scroll.documentVisibleRect.minY, 0)
        XCTAssertTrue(state.showResult(result, selecting: first, client: client))
        XCTAssertEqual(state.contextKey, resultContext)
        coordinator.update(rows: state.listing, context: state.contextKey)
        container.layoutSubtreeIfNeeded()
        XCTAssertEqual(container.table.selectedRow, 0)
        let firstRow = container.table.rect(ofRow: 0)
        XCTAssertLessThanOrEqual(container.scroll.documentVisibleRect.minY, firstRow.minY)
        XCTAssertGreaterThanOrEqual(container.scroll.documentVisibleRect.maxY, firstRow.maxY)
    }

    func testRefreshingKeepsFooterTextAndTheNativeTableInPlace() async throws {
        let token = "history-transition-" + UUID().uuidString
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config)
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: token, session: session)
        let store = OperationHistoryFixture.store("normal"); store.connection = .ready(client)
        await ReviewFixtureTransport.shared.setOperations(token, operations: store.operations)
        await store.operationHistory.load(client: client, paged: false)
        let (host, window) = AppLibraryFixture.mount(ActivityView(store: store).font(EbbTheme.body).buttonStyle(EbbButtonStyle()), size: CGSize(width: 1112, height: 704))
        defer { window.contentView = nil; session.invalidateAndCancel() }
        let region = CGRect(x: 24, y: 638, width: 500, height: 44)
        let initial = try XCTUnwrap(try RenderedViewText.frames(in: host, labels: ["9 shown"], region: region)["9 shown"])
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? OperationHistoryContainer }.first)
        let tableFrame = table.convert(table.bounds, to: host)
        let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "ops")
        let task = Task { await store.operationHistory.load(client: client, paged: false) }
        await gate.waitUntilHeld()
        do {
            host.layoutSubtreeIfNeeded()
            let reading = try XCTUnwrap(try RenderedViewText.frames(in: host, labels: ["Refreshing history"], region: region)["Refreshing history"])
            XCTAssertEqual(reading.minX, initial.minX, accuracy: 2)
            XCTAssertEqual(reading.minY, initial.minY, accuracy: 2)
            XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === table })
            XCTAssertEqual(table.convert(table.bounds, to: host), tableFrame)
        } catch {
            await gate.release(); await task.value; await ReviewFixtureTransport.shared.unregister(token)
            throw error
        }
        await gate.release(); await task.value
        await ReviewFixtureTransport.shared.unregister(token)
        await store.stop()
    }

    func testWaitingForAnExactReceiptShowsItsPathAndKeepsTheTableInPlace() throws {
        let target = OperationHistoryFixture.operation("Target")
        let other = OperationHistoryFixture.operation("Other", action: "delete")
        for scheme in [ColorScheme.light, .dark] {
            let store = OperationHistoryFixture.store("empty")
            let client = try XCTUnwrap(store.client)
            let state = store.operationHistory
            XCTAssertTrue(state.showResult(.init(planId: target.planId, ops: [target, other]), client: client))
            state.operations = [other]
            let (host, window) = AppLibraryFixture.mount(
                ActivityView(store: store).font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme),
                size: CGSize(width: scheme == .light ? 1112 : 1292, height: 704),
                appearance: NSAppearance(named: scheme == .light ? .aqua : .darkAqua))
            defer { window.contentView = nil }
            let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? OperationHistoryContainer }.first)
            let tableFrame = table.convert(table.bounds, to: host)
            let inspector = CGRect(x: tableFrame.maxX, y: host.bounds.minY,
                                   width: host.bounds.maxX - tableFrame.maxX, height: host.bounds.height)
            let initial = try RenderedViewText.frames(in: host,
                labels: ["Find this cleanup record", "Archive-Target.data", "Put back"], region: inspector)
            XCTAssertNotNil(initial["Find this cleanup record"])
            XCTAssertNotNil(initial["Archive-Target.data"])
            XCTAssertNil(initial["Put back"])
            XCTAssertEqual(table.table.selectedRow, -1)

            state.operations = [other, target]
            host.layoutSubtreeIfNeeded()
            let loaded = try RenderedViewText.frames(in: host,
                labels: ["Find this cleanup record", "Original location", "Put back"], region: inspector)
            XCTAssertNil(loaded["Find this cleanup record"])
            XCTAssertNotNil(loaded["Original location"])
            XCTAssertNotNil(loaded["Put back"])
            XCTAssertEqual(table.table.selectedRow, 1)
            XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === table })
            XCTAssertEqual(table.convert(table.bounds, to: host), tableFrame)
        }
    }
}
