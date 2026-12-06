import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateReviewLayoutTests: XCTestCase {
    func testEquivalentPathSpellingsStayDistinctInTheReviewAndItsDetails() throws {
        let base = "/Archive/"
        let composed = base + "caf\u{e9}.pdf", decomposed = base + "cafe\u{301}.pdf"
        let files = [composed, decomposed].map {
            PlanItem(path: $0, bytes: 4096, safety: "caution", action: .init(kind: "trash"))
        }
        let plan = Plan(id: "spellings", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                        items: files, bytes: 8192, needsApproval: true)
        let spellings = PlanReviewLocations.spellingLabels(for: files, keeping: [])
        let first = "Location 1 of 2", second = "Location 2 of 2"
        XCTAssertEqual(spellings, [FilePathKey(path: decomposed): first, FilePathKey(path: composed): second])
        XCTAssertEqual(PlanReviewLocations.spellingLabels(for: files.reversed(), keeping: [composed]), spellings)
        XCTAssertTrue(PlanReviewLocations.spellingLabels(for: [files[0], files[0]], keeping: []).isEmpty)
        XCTAssertTrue(PlanReviewLocations.spellingLabels(for: [files[0]], keeping: ["/Inbox/café.pdf"]).isEmpty)

        for scheme in [ColorScheme.light, .dark] {
            let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            let (review, sheet) = AppLibraryFixture.mount(PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false)
                .environment(\.colorScheme, scheme), size: CGSize(width: 820, height: 540), appearance: appearance)
            defer { sheet.contentView = nil }
            let frames = try RenderedViewText.frames(in: review, labels: [first, second], retryMissing: true)
            let a = try XCTUnwrap(frames[first]), b = try XCTUnwrap(frames[second])
            XCTAssertTrue(review.bounds.contains(a) && review.bounds.contains(b) && !a.intersects(b))
            try capture(review, named: "review-locations", scheme: scheme)
            for (index, path) in [composed, decomposed].enumerated() {
                let label = index == 0 ? second : first
                let exact = index == 0 ? "/Archive/caf%C3%A9.pdf" : "/Archive/cafe%CC%81.pdf"
                XCTAssertEqual(FilePathKey(path: path).encodedSpelling, exact)
                let (detail, window) = AppLibraryFixture.mount(PlanItemDetails(item: files[index], spellings: spellings) {}
                    .environment(\.colorScheme, scheme), size: CGSize(width: 560, height: 360), appearance: appearance)
                defer { window.contentView = nil }
                let details = try RenderedViewText.frames(in: detail, labels: [label, exact, "Move to Trash"], retryMissing: true)
                for text in [label, exact, "Move to Trash"] { XCTAssertTrue(detail.bounds.contains(try XCTUnwrap(details[text], text))) }
                try capture(detail, named: "location-detail-\(index)", scheme: scheme)
            }
        }
    }

    func testRecordedKeeperRequiresTheExactRetainedSpelling() throws {
        let first = "/Archive/caf\u{e9}.pdf", second = "/Archive/cafe\u{301}.pdf"
        let item = PlanItem(path: "/Inbox/report.pdf", safety: "caution", action: .init(kind: "trash"), duplicateKeeperPath: first)
        func plan(keeping paths: [String]) -> Plan {
            Plan(id: "paired", created: "", expires: "", source: "ui", items: [item], duplicateKeepPaths: paths)
        }
        let mismatched = plan(keeping: [second])
        XCTAssertNil(mismatched.recordedDuplicateKeeperPaths)
        let detail = PlanItemPresentation(item: item, keeperRecordIsConsistent: mismatched.recordedDuplicateKeeperPaths != nil)
        XCTAssertNil(detail.keeperPath)
        XCTAssertFalse(detail.detailFields.contains { $0.0 == "Selected keeper" })
        let plan = plan(keeping: [first, second])
        let keepers = try XCTUnwrap(plan.recordedDuplicateKeeperPaths)
        XCTAssertEqual(keepers.map { Array($0.utf8) }, [Array(first.utf8)])
        XCTAssertNil(plan.recordedDuplicateKeepers)
        let labels = PlanReviewLocations.spellingLabels(for: [item], keeping: plan.duplicateKeepPaths)
        let view = DuplicatePlanKeptCopies(paths: plan.duplicateKeepPaths, keepers: FilePathSet(keepers), spellings: labels,
                                           showsSearch: false, visible: true, disabled: false)
        let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 620, height: 360))
        defer { window.contentView = nil }
        let texts = ["Selected keeper", "Left unchecked", "/Archive/caf%C3%A9.pdf", "/Archive/cafe%CC%81.pdf"]
        let frames = try RenderedViewText.frames(in: host, labels: texts, retryMissing: true)
        let selected = try XCTUnwrap(frames[texts[0]]), unchecked = try XCTUnwrap(frames[texts[1]])
        for (index, status) in [selected, unchecked].enumerated() {
            XCTAssertLessThan(abs(try XCTUnwrap(frames[texts[index+2]]).midY - status.midY), abs(selected.midY - unchecked.midY))
        }
    }

    func testExtraDetailsShowTheExactKeeperAlongsideTheTrashTarget() throws {
        let target = "/SampleDisk/Inbox/Harbor.pdf"
        let keeper = "/SampleDisk/Originals/Harbor.pdf"
        let encoded = try JSONSerialization.data(withJSONObject: [
            "path": target, "bytes": 8192, "safety": "caution", "action": ["kind": "trash"],
            "duplicateKeeperPath": keeper,
        ])
        let item = try JSONDecoder().decode(PlanItem.self, from: encoded)
        for scheme in [ColorScheme.light, .dark] {
            let details = PlanItemDetails(item: item) {}.environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(details, size: CGSize(width: 820, height: 450),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            try capture(host, named: "duplicate-keeper-details", scheme: scheme)
            let labels = [target, "Keep in place", keeper, "Move to Trash", "You can restore the moved copy from Trash."]
            let visible = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
            for label in labels { XCTAssertNotNil(visible[label], label) }
        }
    }

    func testNarrowDuplicateDetailsKeepBothLongLocationsReadable() throws {
        let common = "/Volumes/Production Archive/Montréal Studio/Documentary delivery/Season 03/Director approvals"
        let keeper = common + "/Original masters/Approved Master.pdf"
        let target = common + "/Client delivery/Delivery Copy.pdf"
        let item = PlanItem(path: target, safety: "caution", action: .init(kind: "trash"), duplicateKeeperPath: keeper)
        let details = PlanItemDetails(item: item) {}.environment(\.colorScheme, .dark)
        let (host, window) = AppLibraryFixture.mount(details, size: CGSize(width: 520, height: 440), appearance: NSAppearance(named: .darkAqua))
        defer { window.contentView = nil }
        try capture(host, named: "duplicate-long-paths", scheme: .dark)
        let labels = ["Keep in place", "Approved Master.pdf", "Move to Trash", "Delivery Copy.pdf"]
        let frames = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
        for label in labels {
            let frame = try XCTUnwrap(frames[label], label)
            XCTAssertTrue(host.bounds.contains(frame), label)
        }
        let keptName = try XCTUnwrap(frames["Approved Master.pdf"])
        let moveHeading = try XCTUnwrap(frames["Move to Trash"])
        XCTAssertTrue(host.isFlipped ? keptName.maxY < moveHeading.minY : keptName.minY > moveHeading.maxY)
    }

    private func capture(_ host: NSView, named name: String, scheme: ColorScheme) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let file = "\(name)-\(scheme == .dark ? "dark" : "light").png"
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            .write(to: URL(fileURLWithPath: directory).appendingPathComponent(file))
    }

    func testLegacyPlanDecodesAndUsesOrdinaryReviewHeading() throws {
        let data = Data(#"{"id":"fixture","created":"","expires":"","source":"native-duplicates","items":[],"bytes":0}"#.utf8)
        let plan = try JSONDecoder().decode(Plan.self, from: data)
        XCTAssertTrue(plan.duplicateKeepPaths.isEmpty)
        XCTAssertNil(plan.recordedDuplicateKeepers)
        let review = PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false)
        let (host, window) = AppLibraryFixture.mount(review, size: CGSize(width: 820, height: 450))
        defer { window.contentView = nil }
        let labels = try RenderedViewText.frames(in: host, labels: ["Review the cleanup", "Stay in place", "Kept file and location"])
        XCTAssertNotNil(labels["Review the cleanup"])
        XCTAssertNil(labels["Stay in place"])
        XCTAssertNil(labels["Kept file and location"])
    }

    func testRetainedScopeLabelsTheSelectedKeeperAndTheUncheckedCopy() throws {
        let keeper = "/SampleDisk/Originals/Harbor.pdf"
        let archive = "/SampleDisk/Archive/Harbor.pdf"
        let targets = ["/SampleDisk/Inbox/Harbor.pdf", "/SampleDisk/Send/Harbor.pdf"]
        func plan(_ paths: [String?]) -> Plan {
            Plan(id: "paired", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                 items: zip(targets, paths).map { target, selected in
                     PlanItem(path: target, bytes: 8192, safety: "caution", action: .init(kind: "trash"),
                              duplicateKeeperPath: selected)
                 }, bytes: 16_384, needsApproval: true, duplicateKeepPaths: [keeper, archive])
        }
        let prepared = plan([keeper, keeper])
        XCTAssertEqual(prepared.recordedDuplicateKeepers, [keeper])
        XCTAssertNil(plan([nil, nil]).recordedDuplicateKeepers)
        XCTAssertNil(plan([keeper, nil]).recordedDuplicateKeepers)
        XCTAssertNil(plan([keeper, targets[0]]).recordedDuplicateKeepers)
        for scheme in [ColorScheme.light, .dark] {
            let view = PlanReviewView(store: EbbStore(), plan: prepared, approveOnly: false).environment(\.colorScheme, scheme)
            let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            let (review, reviewWindow) = AppLibraryFixture.mount(view, size: CGSize(width: 820, height: 560), appearance: appearance)
            defer { reviewWindow.contentView = nil }
            let summary = try RenderedViewText.frames(in: review, labels: ["1 keeper", "1 left unchecked", "Size going to Trash"])
            XCTAssertEqual(summary.count, 3)
            let list = DuplicatePlanKeptCopies(paths: prepared.duplicateKeepPaths, keepers: prepared.recordedDuplicateKeeperPaths.map { FilePathSet($0) },
                                               showsSearch: false, visible: true, disabled: false)
                .background(EbbTheme.paper).environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(list, size: CGSize(width: 820, height: 246), appearance: appearance)
            defer { window.contentView = nil }
            let labels = [keeper, archive, "Selected keeper", "Left unchecked", "Copy location"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(frames[label], label) }
            let between = abs(try XCTUnwrap(frames[keeper]).midY - XCTUnwrap(frames[archive]).midY)
            XCTAssertLessThan(abs(try XCTUnwrap(frames["Selected keeper"]).midY - XCTUnwrap(frames[keeper]).midY), between / 2)
            XCTAssertLessThan(abs(try XCTUnwrap(frames["Left unchecked"]).midY - XCTUnwrap(frames[archive]).midY), between / 2)
            try capture(host, named: "duplicate-keeper-retained", scheme: scheme)
        }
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
            let labels = ["Review duplicate copies", "File and location"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(frames[label], label) }
            let choices = try RenderedViewText.frames(in: host, labels: ["To Trash", "Stay in place"], exact: true)
            let description = try XCTUnwrap(choices["To Trash"])
            let control = try XCTUnwrap(choices["Stay in place"])
            XCTAssertLessThan(description.maxX, control.minX)
            XCTAssertEqual(description.midY, control.midY, accuracy: 4)
            XCTAssertLessThan(control.maxX, 820 - 12)

            let details = DuplicatePlanKeptCopies(paths: paths, showsSearch: false, visible: true, disabled: false)
                .font(EbbTheme.body).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
                .environment(\.colorScheme, scheme)
            let (listHost, listWindow) = AppLibraryFixture.mount(details, size: CGSize(width: 820, height: 230),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { listWindow.contentView = nil }
            let exactLabels = ["Kept file and location", "Copy location"] + paths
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
            let summaryArea = CGRect(x: 0, y: host.isFlipped ? 96 : host.bounds.height - 166, width: 820, height: 70)
            let frames = try RenderedViewText.frames(in: host, labels: ["Stay in place", "Originals", "Size going to Trash"], region: summaryArea)
            let table = try RenderedViewText.frames(in: host, labels: ["File and location"])
            XCTAssertEqual(PlanReviewLocations.keeperLabel(for: keeper, alongside: plan.items), keeperLabel)
            let status = try XCTUnwrap(frames["Stay in place"], "\(scheme): \(frames)")
            let path = try XCTUnwrap(frames["Originals"], "\(scheme): \(frames)")
            let size = try XCTUnwrap(frames["Size going to Trash"], "\(scheme): \(frames)")
            let items = try XCTUnwrap(table["File and location"])
            XCTAssertTrue(host.isFlipped ? status.midY < path.midY : status.midY > path.midY)
            let inset = min(status.minX, path.minX) - 4
            let boundary = floor((status.midY + path.midY) / 2)
            let lower = try RenderedViewPixels.inkBounds(in: host,
                region: CGRect(x: inset, y: boundary - 17, width: 100, height: 17))
            let upper = try RenderedViewPixels.inkBounds(in: host,
                region: CGRect(x: inset, y: boundary, width: 100, height: 17))
            XCTAssertGreaterThanOrEqual(upper.minY - lower.maxY, 2, "The keeper label and its path must have a visible gap")
            XCTAssertLessThan(path.maxX, size.minX)
            XCTAssertTrue(host.isFlipped ? path.maxY < items.minY : path.minY > items.maxY)
            XCTAssertTrue(host.bounds.contains(path))
        }
    }

    func testKeptCopiesKeepTheVisibleLocationsDuringAnAsynchronousFilter() async throws {
        let matching = (1...40).map { "/SampleDisk/Studio Footage/Kept-\($0).mov" }
        let paths = ["/SampleDisk/Other Area/Kept-first.mov"] + matching
        for scheme in [ColorScheme.light, .dark] {
            let view = DuplicatePlanKeptCopies(paths: paths, keepers: [matching[0]], showsSearch: true, visible: true, disabled: false)
                .background(EbbTheme.paper).environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 820, height: 428),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
            let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first)
            let beforeFrame = host.convert(scroll.bounds, from: scroll)
            scroll.contentView.scroll(to: CGPoint(x: 0, y: 164))
            scroll.reflectScrolledClipView(scroll.contentView)
            let position = scroll.documentVisibleRect.minY
            XCTAssertGreaterThan(position, 100)
            field.stringValue = "Studio Footage"
            XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(field.action), to: field.target, from: field))
            host.layoutSubtreeIfNeeded()
            let status = "Showing previous locations"
            XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: [status])[status])
            XCTAssertEqual(scroll.documentVisibleRect.minY, position, accuracy: 1)
            XCTAssertEqual(host.convert(scroll.bounds, from: scroll), beforeFrame)
            try capture(host, named: "kept-copies-search-pending", scheme: scheme)

            let final = "40 of 41 kept locations"
            var painted = false
            for _ in 0..<40 {
                try await Task.sleep(for: .milliseconds(15))
                host.layoutSubtreeIfNeeded()
                if try RenderedViewText.frames(in: host, labels: [final])[final] != nil { painted = true; break }
            }
            XCTAssertTrue(painted)
            XCTAssertEqual(scroll.documentVisibleRect.minY, 0, accuracy: 1)
            XCTAssertEqual(host.convert(scroll.bounds, from: scroll), beforeFrame)
            let labels = [matching[0], "Selected keeper", "Left unchecked"]
            let finalRows = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(finalRows[label], label) }
            scroll.contentView.scroll(to: CGPoint(x: 0, y: 144))
            scroll.reflectScrolledClipView(scroll.contentView)
            try await Task.sleep(for: .milliseconds(25))
            host.layoutSubtreeIfNeeded()
            XCTAssertGreaterThan(scroll.documentVisibleRect.minY, 90)

            let action = try XCTUnwrap(field.action)
            field.stringValue = "Kept-2"
            XCTAssertTrue(NSApp.sendAction(action, to: field.target, from: field))
            host.layoutSubtreeIfNeeded()
            XCTAssertGreaterThan(scroll.documentVisibleRect.minY, 90)
            field.stringValue = ""
            XCTAssertTrue(NSApp.sendAction(action, to: field.target, from: field))
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(25))
            let reopened = ["41 of 41 kept locations", paths[0]]
            let allRows = try RenderedViewText.frames(in: host, labels: reopened)
            for label in reopened { XCTAssertNotNil(allRows[label], label) }
            XCTAssertEqual(scroll.documentVisibleRect.minY, 0, accuracy: 1)
            XCTAssertEqual(host.convert(scroll.bounds, from: scroll), beforeFrame)
        }
    }
}
