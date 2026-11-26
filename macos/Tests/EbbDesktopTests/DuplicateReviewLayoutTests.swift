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
        let labels = try RenderedViewText.frames(in: host, labels: ["Review the cleanup", "Stays in place", "Copies staying in place"])
        XCTAssertNotNil(labels["Review the cleanup"])
        XCTAssertNil(labels["Stays in place"])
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
            let labels = ["Review duplicate copies", "2 copies stay in place", "Kept locations", "File and location"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(frames[label], label) }
            let description = try XCTUnwrap(frames[labels[1]])
            let control = try XCTUnwrap(frames[labels[2]])
            XCTAssertLessThan(description.maxX, control.minX)
            XCTAssertEqual(description.midY, control.midY, accuracy: 4)
            XCTAssertLessThan(control.maxX, 820 - 12)

            let title = "Copies staying in place"
            let details = PlanKeptLocationsView(paths: paths, onClose: {})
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

    func testSingleKeeperShowsItsRecordedPathBeforeOpeningDetails() throws {
        for scheme in [ColorScheme.light, .dark] {
            let shared = "Quarterly Archive - approved production records - version 2026.11.25.pdf"
            let commonPrefix = "/SampleDisk/Projects/Organisational records/2026/Quarterly reviews/Global distribution/"
            let keeper = commonPrefix + "Originals/Deliverables/Delivered/" + shared
            let target = commonPrefix + "Incoming/Deliverables/Delivered/" + shared
            let keeperLabel = "Originals › … › Delivered › " + shared
            let plan = Plan(id: "fixture", created: "", expires: "", source: "native-duplicates",
                            items: [PlanItem(path: target, safety: "caution", action: .init(kind: "trash"))],
                            needsApproval: true, duplicateKeepPaths: [keeper])
            let view = PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false)
                .environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 820, height: 450),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let summaryArea = CGRect(x: 0, y: host.isFlipped ? 48 : host.bounds.height - 104, width: 820, height: 56)
            let frames = try RenderedViewText.frames(in: host, labels: ["Stays in place", "Originals", "Full path"], region: summaryArea)
            let table = try RenderedViewText.frames(in: host, labels: ["File and location"])
            XCTAssertEqual(PlanReviewLocations.keeperLabel(for: keeper, alongside: plan.items), keeperLabel)
            let status = try XCTUnwrap(frames["Stays in place"], "\(scheme): \(frames)")
            let path = try XCTUnwrap(frames["Originals"], "\(scheme): \(frames)")
            let action = try XCTUnwrap(frames["Full path"], "\(scheme): \(frames)")
            let items = try XCTUnwrap(table["File and location"])
            let following = host.isFlipped ? [status.midY, path.midY, path.maxY, items.minY]
                : [-status.midY, -path.midY, -path.minY, -items.maxY]
            XCTAssertLessThan(following[0], following[1])
            let textArea = status.union(path).insetBy(dx: -2, dy: -2)
            XCTAssertEqual(try RenderedHeadingPixels.paintedBands(in: host, region: textArea), 2,
                "The heading and the recorded path must paint on separate rows")
            XCTAssertLessThan(path.maxX, action.minX)
            XCTAssertLessThan(following[2], following[3])
            XCTAssertTrue(host.bounds.contains(path))
        }
    }
}
