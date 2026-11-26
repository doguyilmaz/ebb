import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PlanReviewSearchTests: XCTestCase {
    func testFindsRecordedPathsAndTitlesWithoutMergingSameNamedItems() {
        let items = [
            PlanItem(path: "/Studio/North/Résumé.pdf", safety: "caution", action: .init(kind: "trash")),
            PlanItem(path: "/Studio/South/Résumé.pdf", safety: "regenerable", action: .init(kind: "delete"), blocked: "Protected"),
            PlanItem(path: "/Studio/.Trash", title: "Studio Trash contents", safety: "caution", action: .init(kind: "empty-trash")),
            PlanItem(path: "/Studio/session.recent", safety: "caution", action: .init(kind: "trash"),
                     appContext: .init(name: "Harbor", role: "data", relation: "recent-documents"))
        ]
        XCTAssertNil(PlanReviewFilter(query: " \n ", items: items))
        XCTAssertEqual(PlanReviewFilter(query: " RESUME.PDF ", items: items)?.indices, [0, 1])
        XCTAssertEqual(PlanReviewFilter(query: "/Studio/South/Résumé.pdf", items: items)?.groups, [.kept: [1]])
        XCTAssertEqual(PlanReviewFilter(query: "Studio Trash contents", items: items)?.groups, [.permanent: [2]])
        XCTAssertEqual(PlanReviewFilter(query: "Recent documents", items: items)?.groups, [.trash: [3]])
        XCTAssertEqual(PlanReviewFilter(query: "/Studio/West", items: items)?.indices, [])
    }

    func testBackgroundSearchKeepsExactIndexAndHonorsCancellation() async {
        let count = PlanReviewFilter.backgroundThreshold
        let items = (0..<count).map { index in
            PlanItem(path: "/Studio/Outtakes \(index)/Take.mov", safety: "caution", action: .init(kind: "trash"))
        }
        let query = "/Outtakes \(count - 1)/"
        let match = await PlanReviewFilter.searchInBackground(query: query, items: items)
        XCTAssertEqual(match?.query, query)
        XCTAssertEqual(match?.groups, [.trash: [count - 1]])

        let cancellation = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await PlanReviewFilter.searchInBackground(query: "Take.mov", items: items)
        }
        let cancelledMatch = await cancellation.value
        XCTAssertNil(cancelledMatch)
    }

    func testFilteredItemsKeepTheFullScopeAndFooterInPlace() async throws {
        let firstTitle = "Opening Shot.mov"
        let items = (0..<12).map { index in
            let title = index == 0 ? firstTitle : "Take \(index).mov"
            return PlanItem(path: "/Studio/Outtakes/\(title)", bytes: 4096, safety: "caution", action: .init(kind: "trash"))
        } + [PlanItem(path: "/Studio/Render Cache/Proxy-Target.mov", bytes: 4096, safety: "regenerable", action: .init(kind: "delete"))]
        let plan = Plan(id: "searchable", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                        items: items, bytes: 53_248, needsApproval: true)
        for scheme in [ColorScheme.light, .dark] {
            let (host, window) = AppLibraryFixture.mount(
                PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false).environment(\.colorScheme, scheme),
                size: CGSize(width: 820, height: 640), appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first)
            let action = try XCTUnwrap(field.action)
            let controls = ["File and location", "Run 13 actions", "Review later"]
            let before = try RenderedViewText.frames(in: host, labels: controls + ["13 items in review", firstTitle])
            XCTAssertNotNil(before["13 items in review"])
            XCTAssertNotNil(before[firstTitle])

            field.stringValue = "Render Cache"
            XCTAssertTrue(NSApp.sendAction(action, to: field.target, from: field))
            host.layoutSubtreeIfNeeded()
            let shown = "remain in this review"
            let filtered = try RenderedViewText.frames(in: host, labels: controls + [shown, "Proxy-Target.mov", "Delete permanently", firstTitle])
            XCTAssertNotNil(filtered[shown])
            XCTAssertNotNil(filtered["Proxy-Target.mov"])
            XCTAssertNotNil(filtered["Delete permanently"])
            XCTAssertNil(filtered[firstTitle])
            for label in controls {
                let initial = try XCTUnwrap(before[label], label)
                let current = try XCTUnwrap(filtered[label], label)
                XCTAssertEqual(initial.midX, current.midX, accuracy: 2, label)
                XCTAssertEqual(initial.midY, current.midY, accuracy: 2, label)
            }

            field.stringValue = "No such target"
            XCTAssertTrue(NSApp.sendAction(action, to: field.target, from: field))
            host.layoutSubtreeIfNeeded()
            let empty = try RenderedViewText.frames(in: host, labels: ["No matching files or locations", "Run 13 actions"])
            XCTAssertNotNil(empty["No matching files or locations"])
            XCTAssertNotNil(empty["Run 13 actions"])

            field.stringValue = ""
            XCTAssertTrue(NSApp.sendAction(action, to: field.target, from: field))
            host.layoutSubtreeIfNeeded()
            let restored = try RenderedViewText.frames(in: host, labels: ["13 items in review", firstTitle])
            XCTAssertNotNil(restored["13 items in review"])
            XCTAssertNotNil(restored[firstTitle])
        }
    }
}
