import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateReviewLayoutTests: XCTestCase {
    func testLegacyPlanDecodesAndUsesOrdinaryReviewHeading() throws {
        let data = Data(#"{"id":"fixture","created":"","expires":"","source":"native-duplicates","items":[],"bytes":0}"#.utf8)
        let plan = try JSONDecoder().decode(Plan.self, from: data)
        XCTAssertTrue(plan.duplicateKeepPaths.isEmpty)
        let review = PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false)
        let (host, window) = AppLibraryFixture.mount(review, size: CGSize(width: 820, height: 450))
        defer { window.contentView = nil }
        let labels = try RenderedViewText.frames(in: host, labels: ["Review the cleanup", "1 copy stays", "Copies staying in place"])
        XCTAssertNotNil(labels["Review the cleanup"])
        XCTAssertNil(labels["1 copy stays"])
        XCTAssertNil(labels["Copies staying in place"])
    }

    func testKeeperControlAndExactLocationsFitInBothAppearances() throws {
        for scheme in [ColorScheme.light, .dark] {
            let extras = ["/SampleDisk/Incoming A", "/SampleDisk/Incoming B"].map {
                PlanItem(path: $0 + "/report.pdf", safety: "caution", action: .init(kind: "trash"))
            }
            let paths = ["/SampleDisk/Approved C/Report.pdf", "/SampleDisk/Retained D/Report.pdf"]
            let plan = Plan(id: "fixture", created: "", expires: "", source: "native-duplicates",
                            items: extras, needsApproval: true, duplicateKeepPaths: paths)
            let decoded = try JSONDecoder().decode(Plan.self, from: JSONEncoder().encode(plan))
            XCTAssertEqual(decoded.duplicateKeepPaths, paths)
            XCTAssertEqual(decoded.items.map(\.path), extras.map(\.path))
            let review = PlanReviewView(store: EbbStore(), plan: decoded, approveOnly: false)
                .environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(review, size: CGSize(width: 820, height: 560))
            defer { window.contentView = nil }
            let labels = ["Review duplicate copies", "Check which copies go to Trash", "2 copies stay", "File and location"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(frames[label], label) }
            let description = try XCTUnwrap(frames[labels[1]])
            let control = try XCTUnwrap(frames[labels[2]])
            XCTAssertLessThan(description.maxX, control.minX)
            XCTAssertEqual(description.midY, control.midY, accuracy: 4)
            XCTAssertLessThan(control.maxX, 820 - 12)

            let title = "Copies staying in place"
            let details = PlanKeptCopiesView(paths: paths) {}
                .font(EbbTheme.body).environment(\.colorScheme, scheme)
            let (listHost, listWindow) = AppLibraryFixture.mount(details, size: CGSize(width: 820, height: 230))
            defer { listWindow.contentView = nil }
            let exactLabels = [title, "Back to items", "Copy location"] + paths
            let locations = try RenderedViewText.frames(in: listHost, labels: exactLabels)
            for label in exactLabels { XCTAssertNotNil(locations[label], label) }
            let first = try XCTUnwrap(locations[paths[0]])
            let second = try XCTUnwrap(locations[paths[1]])
            XCTAssertFalse(first.intersects(second))
            XCTAssertTrue(listHost.bounds.contains(first))
            XCTAssertTrue(listHost.bounds.contains(second))
        }
    }
}
