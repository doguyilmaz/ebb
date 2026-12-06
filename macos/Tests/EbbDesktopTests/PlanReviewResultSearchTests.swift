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
        XCTAssertEqual(results.attentionIndices, [1, 3])
        XCTAssertEqual(results.initialScope, .attention)
        XCTAssertEqual(PlanReviewFilter(query: "Master.mov", source: source)?.indices, [0, 2, 3])
        XCTAssertEqual(PlanReviewFilter(query: "Master.mov", source: source)?.attentionIndices, [3])
        XCTAssertEqual(results.scopedIndices(.outcome(.kept)), [2])
        XCTAssertEqual(results.scopedIndices(.outcome(.unprocessed)), [3])
        XCTAssertEqual(PlanReviewFilter(query: "Master.mov", source: source)?.resultIndices(.outcome(.trashed)), [0])
        XCTAssertEqual(PlanReviewFilter(query: "North/Master", source: source)?.resultIndices(.outcome(.unprocessed)), [])
        XCTAssertEqual(PlanReviewFilter(query: "Recorded Remainder", source: source)?.indices, [1])
        let south = await PlanReviewFilter.searchInBackground(query: "South/Master", source: source)
        XCTAssertEqual(south?.attentionIndices, [3])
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

    func testSuccessfulRowWithReceiptWarningRemainsInAttentionScope() throws {
        let item = PlanItem(path: "/Studio/Archive.mov", safety: "caution", action: .init(kind: "trash"))
        let receipt = EbbCore.Operation(id: "receipt-0", planId: "receipt", path: item.path,
                                        action: "trash", time: "", result: "done", logError: "Receipt could not be saved")
        let result = PlanResult(planId: "receipt", done: 1, ops: [receipt])
        let rows = PlanReviewResults(result: result, items: [item])
        XCTAssertEqual(rows.attentionIndices, [0])
        XCTAssertEqual(rows.initialScope, .all, "A one-row result needs no attention filter")
        XCTAssertEqual(PlanReviewFilter(query: "Archive", source: .results(rows))?.attentionIndices, [0])
        XCTAssertEqual(PlanReviewTally.completed(result).first?.title, "In Trash")
        XCTAssertEqual(rows.scopedIndices(.outcome(.trashed)), [0])
    }

    func testResultsDistinguishPartialTrashFromFailureAndKeptFromUnprocessed() {
        let states = [
            ("trash", "done"), ("delete", "done"), ("trash", "refused"),
            ("empty-trash", "failed"), ("delete", "failed"), ("manual", ""), ("trash", "")
        ]
        let items = states.enumerated().map { index, state in
            PlanItem(path: "/Fixture/Section \(index)/Master.mov", safety: "caution", action: .init(kind: state.0))
        }
        let ops = states.prefix(5).enumerated().map { index, state in
            EbbCore.Operation(id: "mixed-\(index)", planId: "mixed", path: items[index].path, action: state.0,
                time: "", result: state.1, trashOutcome: index == 3 ? .init(removed: 1, entries: []) : nil)
        }
        let result = PlanResult(planId: "mixed", done: 2, refused: 1, failed: 2, manual: 1, unprocessed: 1, ops: ops)
        let rows = PlanReviewResults(result: result, items: items)
        XCTAssertEqual(rows.outcomeIndices, [
            .trashed: [0], .completed: [1], .kept: [2, 5], .partial: [3], .failed: [4], .unprocessed: [6]
        ])
        XCTAssertEqual(rows.tallies.compactMap(\.outcome), [.trashed, .completed, .kept, .partial, .failed, .unprocessed])
        XCTAssertEqual(rows.tallies.map(\.count), [1, 1, 2, 1, 1, 1])
        let search = PlanReviewFilter(query: "Section 5", source: .results(rows))
        XCTAssertEqual(search?.resultIndices(.outcome(.kept)), [5])
        XCTAssertEqual(search?.resultIndices(.attention), [])
    }

    func testReceiptIsVisibleWhileCleanupRefreshIsStillWaiting() async throws {
        let item = PlanItem(path: "/Studio/North/Master.mov", bytes: 4096,
                            safety: "caution", action: .init(kind: "trash"))
        let plan = Plan(id: "receipt", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                        items: [item], bytes: 4096, needsApproval: false)
        let moved = EbbCore.Operation(id: "receipt-0", planId: plan.id, path: item.path, action: "trash",
            time: "2026-11-28T00:00:00Z", bytes: 4096, result: "done", trashUrl: "/Studio/.Trash/Master.mov",
            trashIdentity: "owned-fixture")
        let result = PlanResult(planId: plan.id, freed: 4096, done: 1, ops: [moved])
        let transport = ReviewFixtureTransport.shared
        let token = "result-before-refresh-" + UUID().uuidString
        await transport.register(token, reviews: [PendingReview(plan: plan, state: "review")], execution: result)
        defer { Task { await transport.unregister(token) } }
        let status = await transport.hold(token, endpoint: "status")

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: token,
                                   session: URLSession(configuration: configuration))
        let store = EbbStore()
        store.connection = .ready(client)
        store.selectedPaths = [item.path]
        let (host, window) = AppLibraryFixture.mount(PlanReviewView(store: store, plan: plan, approveOnly: false),
                                                     size: CGSize(width: 820, height: 450))
        defer { window.contentView = nil }
        let enter = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r",
            isARepeat: false, keyCode: 36))
        window.sendEvent(enter)
        await status.waitUntilHeld()

        host.layoutSubtreeIfNeeded()
        let labels = ["Cleanup result", "In Trash", "Trashed item size", "Open Removed files", "Close", "Preparing cleanup"]
        let frames = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels.dropLast() { XCTAssertNotNil(frames[label], label) }
        XCTAssertNil(frames["Preparing cleanup"])
        XCTAssertTrue(store.cleaning, "The operation still owns refresh and admission")
        XCTAssertTrue(store.selectedPaths.isEmpty, "A completed file leaves the checked draft before the result appears")
        let writes = await transport.writes(token)
        XCTAssertEqual(writes, ["approve", "execute"])

        await status.release()
        for _ in 0..<100 where store.cleaning { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertFalse(store.cleaning)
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
            let toggle = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSButton }
                .first { $0.accessibilityIdentifier() == "review.results.attention" })
            XCTAssertEqual(toggle.state, .on)
            let initialLabels = ["2 of 14 results", "Take-1.mov", "Take-2.mov", "Not processed", "Outcome", "Close"]
            let initial = try RenderedViewText.frames(in: host, labels: initialLabels)
            for label in initialLabels where label != "Take-2.mov" { XCTAssertNotNil(initial[label], label) }
            XCTAssertNil(initial["Take-2.mov"])
            toggle.performClick(nil)
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(toggle.state, .off)
            let baseline = try RenderedViewText.frames(in: host, labels: ["Outcome", "Close", "14 results", "Needs attention (2)"])
            for label in ["Outcome", "Close", "14 results", "Needs attention (2)"] { XCTAssertNotNil(baseline[label], label) }
            for label in ["Outcome", "Close"] {
                XCTAssertEqual(try XCTUnwrap(initial[label]).midY, try XCTUnwrap(baseline[label]).midY, accuracy: 2)
            }
            field.stringValue = "South Footage"
            XCTAssertTrue(NSApp.sendAction(action, to: field.target, from: field))
            host.layoutSubtreeIfNeeded()
            let labels = ["Outcome", "Close", "of 14 results", "Master.mov", "Not processed", "In Trash", "Unprocessed"]
            let filtered = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(filtered[label], label) }
            for label in ["Outcome", "Close"] {
                XCTAssertEqual(try XCTUnwrap(filtered[label]).midY, try XCTUnwrap(baseline[label]).midY, accuracy: 2)
            }
            field.stringValue = "North Footage"
            XCTAssertTrue(NSApp.sendAction(action, to: field.target, from: field))
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(toggle.state, .off)
            toggle.performClick(nil)
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(toggle.state, .on)
            let attentionLabels = ["1 of 2 results", "Take-1.mov", "Take-2.mov", "In Trash", "Outcome", "Close"]
            let attention = try RenderedViewText.frames(in: host, labels: attentionLabels)
            for label in attentionLabels where label != "Take-2.mov" { XCTAssertNotNil(attention[label], label) }
            XCTAssertNil(attention["Take-2.mov"])
            for label in ["Outcome", "Close"] {
                XCTAssertEqual(try XCTUnwrap(attention[label]).midY, try XCTUnwrap(baseline[label]).midY, accuracy: 2)
            }
            let writesAfterFiltering = await ReviewFixtureTransport.shared.writes(token)
            XCTAssertEqual(writesAfterFiltering, writes)
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RESULT_REVIEW_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let name = scheme == .dark ? "cleanup-result-dark.png" : "cleanup-result-light.png"
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
            }
        }
    }

    func testSixResultOutcomesRemainReadableInsideTheSummary() throws {
        let outcomes: [PlanReviewOutcome] = [.trashed, .completed, .kept, .partial, .failed, .unprocessed]
        let tallies = outcomes.enumerated().map { index, outcome in
            PlanReviewTally(title: outcome.title, count: 12_128 + index * 16,
                            tone: outcome.tone, outcome: outcome)
        }
        for (scheme, appearance) in [(ColorScheme.light, NSAppearance.Name.aqua), (.dark, .darkAqua)] {
            let (host, window) = AppLibraryFixture.mount(
                PlanReviewSummary(tallies: tallies, bytes: 20_000_000_000, completed: true, selectOutcome: { _ in },
                                  selectedOutcome: .unprocessed, availableOutcomes: Set(outcomes)).environment(\.colorScheme, scheme),
                size: CGSize(width: 772, height: 66), appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            let labels = outcomes.map(\.title) + ["Completed item size"]
            let frames = try RenderedViewText.frames(in: host, labels: labels, exact: true)
            let row = try labels.map { try XCTUnwrap(frames[$0], $0) }
            XCTAssertTrue(row.allSatisfy(host.bounds.contains))
            for (left, right) in zip(row, row.dropFirst()) {
                XCTAssertLessThan(left.maxX, right.minX)
            }
        }
    }

    private func operation(_ index: Int, path: String, status: String) -> EbbCore.Operation {
        EbbCore.Operation(id: "receipt-\(index)", planId: "receipt", path: path, action: "trash",
            time: "", bytes: 4096, result: status)
    }
}
