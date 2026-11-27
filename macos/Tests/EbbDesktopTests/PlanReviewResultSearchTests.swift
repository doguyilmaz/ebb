import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PlanReviewResultSearchTests: XCTestCase {
    func testSearchSeparatesReceiptsManualItemsAndTheUnprocessedTail() async throws {
        let items = [
            PlanItem(path: "/Studio/North/Master.mov", safety: "caution", action: .init(kind: "trash")),
            PlanItem(path: "/Studio/Manual/Master.mov", safety: "caution", action: .init(kind: "manual")),
            PlanItem(path: "/Studio/Cache/Preview.mov", safety: "caution", action: .init(kind: "delete")),
            PlanItem(path: "/Studio/South/Master.mov", safety: "caution", action: .init(kind: "trash"))
        ]
        let moved = operation(0, path: items[0].path, status: "done")
        let failed = EbbCore.Operation(id: "receipt-2", planId: "receipt", path: items[2].path, action: "delete",
            time: "", result: "failed", retainedPath: "/Studio/Recorded Remainder")
        let result = PlanResult(planId: "receipt", done: 1, failed: 1, manual: 1, unprocessed: 1, ops: [moved, failed])
        let results = PlanReviewResults(result: result, items: items)
        let source = PlanReviewFilter.Source.results(results)
        XCTAssertEqual(source.count, 4)
        XCTAssertEqual(PlanReviewFilter(query: "Master.mov", source: source)?.indices, [0, 2, 3])
        XCTAssertEqual(PlanReviewFilter(query: "Recorded Remainder", source: source)?.indices, [1])
        let south = await PlanReviewFilter.searchInBackground(query: "South/Master", source: source)
        let match = try XCTUnwrap(south?.indices.first)
        guard case .planned(let index, let item, let unprocessed) = results[match] else {
            return XCTFail("The untouched file must keep its planned identity")
        }
        XCTAssertEqual(index, 3)
        XCTAssertEqual(item.path, "/Studio/South/Master.mov")
        XCTAssertTrue(unprocessed)
        guard case .planned(let manualIndex, _, let manualUnprocessed) = results[2] else {
            return XCTFail("The manual item has no execution receipt")
        }
        XCTAssertEqual(manualIndex, 1)
        XCTAssertFalse(manualUnprocessed)
    }

    func testSearchRunsOnTheCompletedSheetAndKeepsOriginalOutcomeTotals() async throws {
        let items = (0..<14).map { index in
            let location = index == 13 ? "South Footage" : "North Footage"
            let name = [0, 13].contains(index) ? "Master.mov" : "Take-\(index).mov"
            return PlanItem(path: "/Studio/\(location)/\(name)", bytes: 4096, safety: "caution", action: .init(kind: "trash"))
        }
        let plan = Plan(id: "receipt", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                        items: items, bytes: 57_344, needsApproval: false)
        let ops = items.dropLast().enumerated().map { operation($0.offset, path: $0.element.path, status: $0.offset == 1 ? "refused" : "done") }
        let result = PlanResult(planId: plan.id, freed: 49_152, done: 12, refused: 1, unprocessed: 1, ops: ops)

        for (scheme, appearance) in [(ColorScheme.light, NSAppearance.Name.aqua), (.dark, .darkAqua)] {
            let token = "result-review-" + UUID().uuidString
            await ReviewFixtureTransport.shared.register(token, reviews: [PendingReview(plan: plan, state: "review")], execution: result)
            defer { Task { await ReviewFixtureTransport.shared.unregister(token) } }
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [ReviewURLProtocol.self]
            let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: token,
                                       session: URLSession(configuration: configuration))
            let store = EbbStore()
            store.connection = .ready(client)
            let (host, window) = AppLibraryFixture.mount(
                PlanReviewView(store: store, plan: plan, approveOnly: false).environment(\.colorScheme, scheme),
                size: CGSize(width: 820, height: 640), appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }

            let enter = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
            window.sendEvent(enter)
            for _ in 0..<60 {
                if await ReviewFixtureTransport.shared.writes(token).contains("execute"), !store.cleaning { break }
                try await Task.sleep(nanoseconds: 20_000_000)
            }
            let writes = await ReviewFixtureTransport.shared.writes(token)
            XCTAssertEqual(writes, ["approve", "execute"])
            host.layoutSubtreeIfNeeded()

            let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first)
            let action = try XCTUnwrap(field.action)
            XCTAssertEqual(field.placeholderAttributedString?.string, "Find in results")
            let baseline = try RenderedViewText.frames(in: host, labels: ["Outcome", "Close", "14 results"])
            for label in ["Outcome", "Close", "14 results"] { XCTAssertNotNil(baseline[label], label) }
            field.stringValue = "South Footage"
            XCTAssertTrue(NSApp.sendAction(action, to: field.target, from: field))
            host.layoutSubtreeIfNeeded()
            let labels = ["Outcome", "Close", "of 14 results", "Master.mov", "Not processed", "In Trash", "Unprocessed"]
            let filtered = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(filtered[label], label) }
            for label in ["Outcome", "Close"] {
                XCTAssertEqual(try XCTUnwrap(filtered[label]).midY, try XCTUnwrap(baseline[label]).midY, accuracy: 2)
            }
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RESULT_REVIEW_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let name = scheme == .dark ? "cleanup-result-dark.png" : "cleanup-result-light.png"
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
            }
        }
    }

    private func operation(_ index: Int, path: String, status: String) -> EbbCore.Operation {
        EbbCore.Operation(id: "receipt-\(index)", planId: "receipt", path: path, action: "trash",
            time: "", bytes: 4096, result: status)
    }
}
