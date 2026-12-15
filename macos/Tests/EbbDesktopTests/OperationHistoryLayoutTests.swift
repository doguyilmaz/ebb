import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct OperationHistoryLayoutTests {
    @Test func reusingAnOutcomeCellRestoresItsSingleLineLayout() {
        let receipt = OperationReceipt(operation: OperationHistoryFixture.operation("a"), restored: true)
        let cell = OperationOutcomeCell(frame: CGRect(x: 0, y: 0, width: 190, height: 64))
        cell.configure(receipt, groupedRestore: true)
        cell.layoutSubtreeIfNeeded()
        #expect(cell.detail.isHidden)
        let singleLine = cell.title.frame
        cell.configure(receipt)
        cell.layoutSubtreeIfNeeded()
        #expect(!cell.detail.isHidden)
        #expect(!cell.title.frame.intersects(cell.detail.frame))
        cell.configure(receipt, groupedRestore: true)
        cell.layoutSubtreeIfNeeded()
        #expect(cell.detail.isHidden)
        #expect(cell.title.frame == singleLine)
    }

    @Test func restoreSheetSeparatesEligibleItemsFromOtherActions() throws {
        let store = OperationHistoryFixture.store("long")
        store.operations.append(OperationHistoryFixture.operation("other"))
        store.operations.append(EbbCore.Operation(id: "helper", planId: "review-123", path: "/SampleDisk/helper.plist",
            action: "trash", time: "2026-11-14T12:00:00Z", result: "done", trashUrl: "/SampleDisk/.Trash/helper.plist",
            trashIdentity: "helper-file", appContext: .init(name: "Sample", role: "helper", serviceLabel: "test.worker")))
        let owner = try #require(store.client)
        let recorded = store.operations
        store.engineCapabilities.insert("reviewed-restore-v1")
        let result = PlanResult(planId: "review-123", ops: [OperationHistoryFixture.operation("other")])
        #expect(store.operationHistory.showResult(result, client: owner))
        store.operations = recorded
        let scope = try #require(store.operationHistory.planRestore(for: "review-123"))
        #expect(store.operationHistory.canRestorePlan(scope, client: owner))
        let sheet = OperationPlanRestoreView(store: store, owner: owner, scope: scope) {}
        let (host, window) = AppLibraryFixture.mount(sheet, size: CGSize(width: 680, height: 520))
        defer { window.contentView = nil }
        let labels = ["Put back from this cleanup", "Recorded Trash moves", "restart the helper", "Not included", "Put Back 2 Items"]
        let frames = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
        for label in labels { #expect(frames[label] != nil) }
        if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let data = try #require(bitmap.representation(using: .png, properties: [:]))
            try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("plan-restore.png"))
        }
    }

    @Test func receiptStatesKeepTheNativeTableAndReadableInspectorAtMinimumSize() async throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            var listFrame: CGRect?
            for variant in ["normal", "scoped", "restored", "legacy", "failed", "receipt", "deleted", "long", "busy", "no-matches", "empty", "loading", "disconnected", "paged", "older-loading", "page-error", "refreshing", "older-engine"] {
                let store = OperationHistoryFixture.store(variant)
                var token: String?, session: URLSession?, gate: ReviewResponseGate?, task: Task<Void, Never>?
                if !["loading", "disconnected"].contains(variant) {
                    let key = "operation-layout-" + UUID().uuidString; token = key
                    await ReviewFixtureTransport.shared.register(key, reviews: [])
                    let seed = store.operations
                    let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReviewURLProtocol.self]
                    let transport = URLSession(configuration: config); session = transport
                    let client = try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: key, session: transport)
                    store.connection = .ready(client)
                    if !["paged", "older-loading", "page-error", "refreshing"].contains(variant) {
                        let data = variant == "older-engine" ? (0..<500).map { OperationHistoryFixture.operation("\($0)") } : seed
                        let selection = store.operationHistory.selectedID
                        await ReviewFixtureTransport.shared.setOperations(key, operations: data)
                        await store.operationHistory.load(client: client, paged: false)
                        store.operationHistory.selectedID = selection ?? store.operationHistory.selectedID
                        if variant == "scoped", let operation = seed.first(where: { $0.id == "b" }) {
                            store.engineCapabilities.insert("reviewed-restore-v1")
                            store.operationHistory.showResult(.init(planId: operation.planId, ops: [operation]), client: client)
                        }
                    } else {
                        await ReviewFixtureTransport.shared.setOperationPages(key, pages: ["": .init(ops: seed, nextCursor: "old", source: "log"), "old": .init(source: "log")], failures: variant == "page-error" ? ["old": 409] : [:])
                        await store.operationHistory.load(client: client, paged: true)
                        store.operationHistory.selectedID = "b"
                        if variant == "page-error" { await store.operationHistory.load(client: client, paged: true, older: true) }
                        if variant == "older-loading" || variant == "refreshing" {
                            let held = await ReviewFixtureTransport.shared.hold(key, endpoint: "page"); gate = held
                            task = Task { await store.operationHistory.load(client: client, paged: true, older: variant == "older-loading") }
                            await held.waitUntilHeld()
                        }
                    }
                }
                do {
                let host = NSHostingView(rootView: ActivityView(store: store).frame(width: 1112, height: 704).font(EbbTheme.body).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                host.frame = CGRect(x: 0, y: 0, width: 1112, height: 704)
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }
                window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                if variant == "scoped" {
                    let labels = ["This cleanup", "Put back from Trash", "All history"]
                    let frames = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
                    for label in labels { #expect(frames[label] != nil) }
                }
                let native = try #require(OperationHistoryFixture.views(host).compactMap { $0 as? OperationHistoryContainer }.first)
                let frame = host.convert(native.scroll.bounds, from: native.scroll)
                #expect(frame.height >= 400 && frame.width >= 680)
                if let listFrame { #expect(frame == listFrame) } else { listFrame = frame }
                #expect(native.table.numberOfRows == (store.client == nil ? 0 : store.operationHistory.listing.count))
                if native.table.numberOfRows > 0, let cell = native.table.view(atColumn: 3, row: 0, makeIfNecessary: true) as? OperationDateCell {
                    cell.layoutSubtreeIfNeeded()
                    #expect(!cell.time.stringValue.isEmpty)
                    #expect(cell.day.intrinsicContentSize.width <= cell.day.bounds.width)
                    #expect(cell.time.intrinsicContentSize.width <= cell.time.bounds.width)
                }
                print("OPERATION_HISTORY_LAYOUT \(variant) \(appearance) listFrame=\(frame) rows=\(native.table.numberOfRows)")
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                    let png = try #require(bitmap.representation(using: .png, properties: [:]))
                    try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                    try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("operation-history-\(variant)-\(appearance).png"))
                }
                } catch {
                    await finish(token: token, session: session, gate: gate, task: task); throw error
                }
                await finish(token: token, session: session, gate: gate, task: task)
            }
        }
    }
    private func finish(token: String?, session: URLSession?, gate: ReviewResponseGate?, task: Task<Void, Never>?) async {
        await gate?.release(); await task?.value; session?.invalidateAndCancel()
        if let token { await ReviewFixtureTransport.shared.unregister(token) }
    }
}
